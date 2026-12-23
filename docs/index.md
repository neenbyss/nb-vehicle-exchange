---
title: nb-vehicle-exchange
description: Compraventa de vehículos usados entre jugadores, concesionarios, negociación, documentos digitales e historial.
resource: nb-vehicle-exchange
version: 1.0.0
page: index
---

# nb-vehicle-exchange

## Qué hace

nb-vehicle-exchange convierte la compraventa de vehículos usados en una economía completa. Los jugadores venden entre ellos o negocian con concesionarios, confirman un documento digital y reciben el vehículo con su historial actualizado. Los dueños de concesionarios gestionan inventario, personal, comisiones y estadísticas desde el propio juego.

## Por dónde empezar

| Página | Qué encontrarás |
|---|---|
| [Instalación](instalacion.md) | Requisitos, orden de arranque, base de datos y permisos. |
| [Uso](uso.md) | Qué hace cada pantalla, cómo se crea un concesionario y qué se ajusta en la configuración. |
| [Comandos y exports](comandos.md) | Comandos, permisos, teclas, exports y eventos para otros recursos. |
| [Integraciones](integraciones.md) | Frameworks, garajes, cuentas de negocio, policía y fotos de vehículos. |
| [Errores comunes](problemas.md) | Síntomas frecuentes, su causa y cómo resolverlos. |

## Qué incluye

| Área | Detalle |
|---|---|
| Venta entre jugadores | Oferta, contraoferta, confirmación de las dos partes y pago. |
| Concesionarios | Varios negocios independientes con saldo, inventario, personal y reglas propias. |
| Consignación | El concesionario vende un vehículo ajeno y reparte el importe entre el titular y el negocio. |
| Documentos digitales | Un documento numerado por operación, con confirmaciones y versión final. |
| Historial | Recorrido permanente de cada vehículo, incluso tras cambiar la matrícula. |
| Comisiones | Fija, porcentaje sobre venta o sobre margen, por empleado y con pago pendiente. |
| Estadísticas | Ventas, margen bruto, comisiones y comparativa por periodo y empleado. |
| Creator | Creación y edición de concesionarios y espacios de exhibición dentro del juego. |
| Venta automática | Compra y venta sin empleado dentro de un horario y con límites propios. |
| Administración | Búsqueda global, auditoría, correcciones y recuperación de operaciones. |
| Idiomas | Español e inglés incluidos. |

## Compatibilidad

| Requisito | Estado |
|---|---|
| ESX Legacy, QBCore, Qbox | Soportado |
| `ox_lib` | Obligatorio |
| `oxmysql` | Obligatorio |
| `ox_target`, `qb-target` | Soportado |
| `nb-police-creator` | Opcional |
| `nb-carmanager` | Opcional |
| OneSync | Recomendado |
