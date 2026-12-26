---
title: Errores comunes
description: Síntomas frecuentes de nb-vehicle-exchange, su causa y cómo solucionarlos.
resource: nb-vehicle-exchange
version: 1.1.1
page: problemas
---

# Errores comunes

Revisa primero la consola del servidor y la consola del cliente (F8).

## Soluciones rápidas

| Síntoma | Causa | Solución |
|---|---|---|
| `/vehicle-exchange-admin` responde **No tienes permiso**. | Tu licencia no tiene `nb_vehicle_exchange.admin`. | Revisa las líneas de [Dar permisos](instalacion.md) y reinicia el servidor. |
| La tablet no abre. | Falta `ox_lib` o el recurso arrancó antes que el framework. | Pon `ensure ox_lib` y el framework antes de `ensure nb-vehicle-exchange`. |
| Una venta falla con **El garaje no respondió**. | El garaje no arrancó o su tabla no tiene las columnas esperadas. | Comprueba en `vehicle-exchange-status` el garaje detectado y revisa la consola. |
| Una venta falla con **No hay fondos suficientes** o **Una de las partes no está conectada** al confirmar. | En ese momento el comprador no tenía saldo o la otra parte estaba desconectada. No se movió dinero. | Resuelve la causa y vuelve a confirmar la operación; no hace falta crear otra oferta. |
| Una operación aparece como **Revisión manual** en Administración. | El servidor se detuvo mientras se cobraba, o un reembolso no llegó a completarse. No se reintenta sola para no cobrar dos veces. | Revisa los saldos del jugador y del concesionario y corrige a mano lo que falte. |
| Un vehículo no aparece en **Mis vehículos**. | Su matrícula no está registrada y no se encontró en el garaje. | Pulsa **Sincronizar garaje** o incorpóralo desde la administración. |
| **Pagar comisiones** falla con **No hay fondos suficientes**. | La cuenta del negocio no cubre la comisión. | Ingresa fondos o paga menos comisiones a la vez. |
| Al guardar un concesionario aparece **El color no es válido** o **La dirección del logotipo debe empezar por https://**. | El color admite solo `#rrggbb` y el logotipo solo direcciones `https://`. | Elige el color con el selector y pega una dirección de imagen segura, o deja el campo vacío. |
| La venta automática no aparece. | Está desactivada o fuera de su horario. | Actívala en la configuración del negocio y revisa su franja horaria. |

## Soluciones detalladas

### El concesionario no aparece a los jugadores

**Causa:** el establecimiento sigue en borrador o está desactivado.

1. Abre `/vehicle-exchange-creator`.
2. Comprueba que el estado es publicado y que tiene dueño asignado.
3. Si estaba desactivado, pulsa **Activar**.

**Comprobación:** el concesionario aparece en `Concesionarios` en la tablet de un jugador.

### El empleado no puede abrir el panel empresarial

**Causa:** no tiene ficha en ese concesionario o está suspendido o despedido.

1. Abre `/vehicle-exchange-dealer` con el dueño del negocio.
2. Entra en **Empleados** y revisa el estado del jugador.
3. Si falta, contrátalo con permiso de acceso; si está suspendido o despedido, reactívalo o vuelve a contratarlo.

**Comprobación:** el empleado abre `/vehicle-exchange-dealer` y ve su puesto.

### La operación falla a mitad

**Causa:** un paso de la transferencia no respondió, por ejemplo el garaje o el pago.

1. Abre `/vehicle-exchange-admin`.
2. Entra en **Operaciones** y localiza la operación fallida.
3. Pulsa **Reintentar** cuando el garaje o el sistema de dinero vuelvan a responder.

**Comprobación:** la operación pasa a terminada o se cierra sin cobrar y el vehículo y el dinero quedan en un solo estado. Si se cerró sin cobrar y hubo cargo, revisa la auditoría y revierte el movimiento.

### El contrato físico no llega al jugador

1. Mira la consola al arrancar: si dice `contract item "nb_contract" is not available`, añade el item como indica la instalación y reinicia `ox_inventory`.
2. Activa `Config.Debug = true` y repite la operación: cada paso escribe una línea `[contrato-item]` con el jugador, el contrato y el motivo del fallo.
3. Si el vendedor tiene el inventario lleno, verá el aviso de falta de espacio. Si pierde el item, puede generar otro: el anterior queda anulado.

## Diagnóstico

Ejecuta este comando en la consola del servidor:

```text
vehicle-exchange-status
```

La salida muestra el framework, el garaje, la cuenta de negocio, la policía, las fotos de vehículos y el estado de la base de datos. Si una integración opcional dice `none`, ese recurso no está iniciado o arrancó después.

## Antes de pedir soporte

- Versión de nb-vehicle-exchange.
- Framework y su versión.
- Garaje, cuenta de negocio y target instalados.
- Pasos para reproducir el problema.
- Error exacto de la consola.
- Captura de pantalla, si el problema es visual.
- Nunca envíes contraseñas, claves de licencia ni webhooks.
