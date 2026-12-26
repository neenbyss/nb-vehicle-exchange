---
title: Changelog
description: Cambios de cada versión de nb-vehicle-exchange.
resource: nb-vehicle-exchange
version: 1.1.1
page: changelog
---

# Changelog

## 1.1.1 - 2026-12-26

### Corregido

- El idioma sigue el del servidor. Antes salía siempre en español.
- La consola ya no se llena de mensajes de diagnóstico.

## 1.1.0 - 2026-12-26

### Añadido

- Las consignaciones se crean desde **Compras**, en el panel del negocio.
- Los avisos en pantalla salen en `nb-hud` cuando está encendido. Sin él, siguen saliendo con `ox_lib`.

### Cambiado

- La tablet del jugador muestra solo sus asuntos. Los paneles de negocio y de administración están aparte.
- Cada empleado ve solo las secciones y los datos que permite su puesto.
- En el Creator eliges a las personas por nombre y la posición se guarda al capturarla.
- El catálogo tiene filtro de precio máximo, y la ficha muestra el estado del motor y la carrocería.

### Corregido

- Las ventas, las compras y las consignaciones se completan cuando firman las dos partes.
- Un pago interrumpido o con la devolución fallida ya no se cobra dos veces. Queda para revisión manual.
- La valoración cuenta las mejoras instaladas de verdad.
- Alejarse de un concesionario ya no borra los vehículos expuestos en los demás.
- Los paneles ya no se quedan bloqueados después de una acción.
- Los datos privados de un vehículo solo los ven su dueño y el personal del concesionario.
- El precio mínimo negociable ya no llega a los jugadores.

## 1.0.0 - 2026-12-22

### Añadido

- Venta entre jugadores con oferta, contraoferta, confirmación de ambas partes, pago y transferencia.
- Concesionarios independientes con saldo, inventario, espacios de exhibición y reglas propias.
- Consignación con reparto entre titular y negocio y retirada del vehículo.
- Documentos digitales numerados con confirmaciones, versiones y correcciones separadas.
- Historial permanente del vehículo con matrículas anteriores y eventos públicos y privados.
- Empleados con puestos, permisos por acción, suspensión, despido y recontratación.
- Comisiones fija, porcentaje sobre venta o sobre margen, por empleado y con pago pendiente.
- Movimientos financieros, retiradas, ajustes y reversiones con auditoría.
- Estadísticas por periodo, por empleado y por categoría con gráficas.
- Creator dentro del juego con borradores, publicación, duplicado y editor visual de exhibición.
- Venta y compra automática con horario, límites y valoración configurable.
- Administración global con búsqueda, correcciones, auditoría y recuperación de operaciones.
- Integraciones opcionales con garajes, cuentas de negocio, `nb-police-creator` y `nb-carmanager`.
- Idiomas español e inglés.
