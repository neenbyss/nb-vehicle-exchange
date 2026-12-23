import { test, expect } from '@playwright/test';

test('player home shows KPIs, offers and vehicles', async ({ page }) => {
  await page.goto('/?player');
  await expect(page.locator('.ns-device')).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Neenbyss Vehicle Exchange' })).toBeVisible();
  await expect(page.locator('.vx-todo')).toContainText('Documentos por firmar');
  await expect(page.locator('.vx-todo')).toContainText('Ofertas por responder');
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
  await expect(page.locator('.vx-hero-body').getByRole('button', { name: 'Vender' })).toBeVisible();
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

test('catalog filters show a result count and can be cleared', async ({ page }) => {
  await page.goto('/?player');
  await page.locator('.ns-nav', { hasText: 'Concesionarios' }).click();
  await page.getByRole('button', { name: 'Ver catálogo' }).first().click();
  await expect(page.locator('.vx-result-bar')).toContainText('2 vehículos');
  await expect(page.getByRole('button', { name: 'Quitar filtros' })).toBeHidden();
  await page.getByRole('spinbutton', { name: 'Precio máximo' }).fill('110000');
  await page.getByRole('button', { name: 'Quitar filtros' }).click();
  await expect(page.getByRole('spinbutton', { name: 'Precio máximo' })).toHaveValue('');
});


test('admin cannot retry a payment whose refund failed, and the creator counts slots', async ({ page }) => {
  await page.goto('/?admin');
  await page.getByRole('button', { name: 'Operaciones', exact: true }).click();
  const stuck = page.locator('tr', { hasText: 'contract:11:complete' });
  await expect(stuck).toContainText('Revisión manual');
  await expect(stuck.getByRole('button', { name: 'Reintentar' })).toHaveCount(0);
  await expect(page.locator('tr', { hasText: 'contract:9:complete' }).getByRole('button', { name: 'Reintentar' })).toHaveCount(1);
  await page.goto('/?creator');
  await expect(page.locator('.vx-fact', { hasText: 'Espacios' })).toContainText('2');
});

test('operations read in the player language and the creator asks before dropping changes', async ({ page }) => {
  await page.goto('/?admin');
  await page.getByRole('button', { name: 'Operaciones', exact: true }).click();
  const delivery = page.locator('tr', { hasText: 'contract:9:complete' });
  await expect(delivery).toContainText('Cierre de contrato');
  await expect(delivery).toContainText('Entrega');
  await expect(delivery).not.toContainText('garage_unavailable');

  await page.goto('/?creator');
  await page.getByRole('button', { name: 'Editar' }).first().click();
  const name = page.getByRole('textbox', { name: 'Nombre' }).first();
  await name.fill('Nombre sin guardar');
  await page.locator('.ns-nav', { hasText: 'Concesionarios' }).click();
  const warning = page.getByRole('alertdialog');
  await expect(warning).toBeInViewport();
  await warning.getByRole('button', { name: 'Seguir editando' }).click();
  await expect(name).toHaveValue('Nombre sin guardar');
  await page.locator('.ns-nav', { hasText: 'Concesionarios' }).click();
  await warning.getByRole('button', { name: 'Descartar cambios' }).click();
  await expect(page.getByRole('button', { name: 'Editar' }).first()).toBeVisible();
});

test('player tablet keeps the business and administration apart and shows no pricing internals', async ({ page }) => {
  await page.goto('/?player');
  const sections = page.locator('.ns-nav-scroll');
  await expect(sections).toContainText('Vender');
  await expect(sections).not.toContainText('Administración');
  await expect(sections).not.toContainText('Mi negocio');
  await expect(page.locator('.ns-player-content')).not.toContainText('Premium Motors');

  await sections.locator('.ns-nav', { hasText: 'Mis vehículos' }).click();
  await page.locator('.ns-card').first().click();
  await expect(page.locator('.vx-hero-body')).toContainText('Estimación');
  await expect(page.locator('.ns-player-content')).not.toContainText('sugerido');
  await expect(page.locator('.ns-player-content')).not.toContainText('Precio de referencia');

  await sections.locator('.ns-nav', { hasText: 'Contratos' }).click();
  await page.locator('.vx-row').first().click();
  await expect(page.locator('.vx-document')).not.toContainText('ID de vehículo');

  await page.locator('.vx-panel-links .ns-nav', { hasText: 'Mi negocio' }).click();
  await expect(page.locator('.ns-admin-header')).toContainText('Resumen del negocio');
});

test('business panel shows each position only what it works with', async ({ page }) => {
  await page.goto('/?dealer&role=receptionist');
  const sections = page.locator('.ns-nav-scroll');
  await expect(sections).toContainText('Inventario');
  for (const hidden of ['Compras', 'Ventas', 'Empleados', 'Finanzas', 'Estadísticas', 'Configuración']) {
    await expect(sections).not.toContainText(hidden);
  }
  await expect(page.locator('.ns-admin-header')).not.toContainText('Saldo');
  await expect(page.locator('.ns-admin-content')).not.toContainText('Saldo');

  await page.goto('/?dealer');
  await page.locator('.ns-nav', { hasText: 'Compras' }).click();
  await page.locator('.vx-row', { hasText: 'Retirada de consignación' }).click();
  await expect(page.getByRole('button', { name: 'Abrir contrato' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Enviar contraoferta' })).toHaveCount(0);
});

test('creator picks the owner by name or ID, and capturing the position saves it', async ({ page }) => {
  await page.goto('/?creator');
  await page.getByRole('button', { name: 'Editar' }).first().click();
  const change = page.getByRole('button', { name: 'Cambiar' });
  await expect(page.locator('.vx-person')).toContainText('Marco Vidal');

  await change.click();
  const search = page.getByRole('combobox', { name: 'Dueño' });
  await search.fill('nobody');
  await expect(page.getByRole('listbox')).toContainText('Nadie conectado');
  await search.press('Escape');
  await expect(page.locator('.vx-person')).toContainText('Marco Vidal');

  await change.click();
  await search.fill('luc');
  await page.getByRole('option', { name: /Lucas Medina/ }).click();
  await expect(page.locator('.vx-person')).toContainText('ID 12');

  await change.click();
  await search.fill('13');
  await search.press('Enter');
  await expect(page.locator('.vx-person')).toContainText('Laura Ruiz');

  await page.locator('.ns-nav', { hasText: 'Ubicación' }).click();
  await expect(page.getByRole('button', { name: 'Aplicar' })).toHaveCount(0);
  await page.getByRole('button', { name: 'Usar mi posición' }).first().click();
  await expect(page.locator('.vx-toast')).toContainText(/coordenadas|posición|ubicación/i);

  await page.locator('.ns-nav', { hasText: 'Publicar' }).click();
  await expect(page.locator('.vx-fact', { hasText: 'Propietario' })).toContainText('Laura Ruiz');
});

test('business panel takes a car on consignment and signs the agreement', async ({ page }) => {
  await page.goto('/?dealer');
  await page.locator('.ns-nav', { hasText: 'Compras' }).click();
  await page.getByRole('button', { name: 'Consignar' }).click();
  await page.locator('.vx-chip', { hasText: 'Lucas Medina' }).click();
  await page.locator('.vx-chip', { hasText: 'Bravado Buffalo S' }).click();
  await page.getByRole('spinbutton', { name: 'Precio de venta' }).fill('100000');
  await page.getByRole('spinbutton', { name: 'Precio mínimo' }).fill('90000');
  await expect(page.getByRole('spinbutton', { name: 'Comisión %' })).toHaveValue('10');
  await page.getByRole('button', { name: 'Crear acuerdo' }).click();
  await expect(page.locator('.ns-toolbar').getByRole('button', { name: 'Firmar' })).toBeVisible();
});

test('panels keep working after an action instead of staying busy', async ({ page }) => {
  await page.goto('/?dealer');
  await page.locator('.ns-nav', { hasText: 'Compras' }).click();
  await page.locator('.vx-chip', { hasText: 'Lucas Medina' }).click();
  await page.locator('.vx-chip', { hasText: 'Bravado Buffalo S' }).click();
  await page.locator('input[type="number"]').fill('82000');
  await page.getByRole('button', { name: 'Enviar oferta de compra' }).click();
  await expect(page.locator('.vx-toast')).toContainText('Oferta enviada');
  await page.locator('.ns-nav', { hasText: 'Inventario' }).click();
  await page.locator('.ns-table tbody tr').first().getByRole('button', { name: 'Detalles' }).click();
  await expect(page.locator('.vx-hero-body h2')).toHaveText('Bravado Buffalo S');

  await page.goto('/?admin');
  await page.locator('.ns-nav', { hasText: 'Vehículos' }).click();
  await page.getByRole('textbox', { name: /Matrícula/i }).first().fill('NEW123');
  await page.getByRole('combobox', { name: 'Dueño' }).fill('luc');
  await page.getByRole('option', { name: /Lucas Medina/ }).click();
  await page.getByRole('button', { name: 'Incorporar' }).click();
  await expect(page.locator('.vx-hero-body h2')).toBeVisible();
});

