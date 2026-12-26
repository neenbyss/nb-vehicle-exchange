---
title: Instalación
description: Instala nb-vehicle-exchange, prepara la base de datos, da permisos y comprueba que funciona.
resource: nb-vehicle-exchange
version: 1.1.0
page: instalacion
---

# Instalación

## Requisitos

| Recurso | Obligatorio | Para qué |
|---|---|---|
| ESX Legacy, QBCore o Qbox | Sí | Identifica al jugador, su trabajo y su dinero. |
| `ox_lib` | Sí | Comandos, menús, notificaciones y teclas. |
| `oxmysql` | Sí | Guarda concesionarios, vehículos, operaciones y contratos. |
| `ox_target` o `qb-target` | No | Abre los puntos de atención y las fichas de exhibición apuntando. Sin target se usa la tecla `E`. |

## Instalar

1. Copia la carpeta `nb-vehicle-exchange` dentro de `resources`. No cambies el nombre de la carpeta.
2. Añade las líneas de arranque a tu `server.cfg`, después del framework y del garaje:

    ```cfg
    setr nb:locale es
    ensure ox_lib
    ensure oxmysql
    ensure nb-vehicle-exchange
    ```

    `setr nb:locale es` pone en español todos los recursos Neenbyss; usa `en` para inglés. Sin esa línea, cada jugador ve su idioma de `ox_lib`.

3. Reinicia el servidor. El recurso crea sus tablas y no necesita importar nada.
4. Da permisos de administrador a tu licencia con la sección siguiente.

## Base de datos

El recurso crea sus tablas automáticamente la primera vez que arranca y las actualizaciones conservan tus datos. Si prefieres controlar el esquema a mano, pon `Config.Database.autoMigrate` en `false` e importa el archivo SQL que acompaña al recurso.

## Dar permisos

```cfg
add_ace group.admin nb_vehicle_exchange.admin allow
add_principal identifier.license:YOUR_LICENSE group.admin
```

Solo `nb_vehicle_exchange.admin` abre el panel de administración y el creator. Los empleados de un concesionario no necesitan permisos: su acceso depende del puesto que les asigna el dueño del negocio. Tienes la lista completa en [Comandos y exports](comandos.md).

## Contrato físico (opcional, ox_inventory)

Si usas `ox_inventory`, añade este item a `ox_inventory/data/items.lua` y reinicia `ox_inventory`. Sin él el contrato físico no se puede entregar:

```lua
['nb_contract'] = {
    label = 'Contrato de compraventa',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'Contrato de compraventa de un vehículo. El comprador lo usa para firmar.',
},
```

Al arrancar, la consola indica si el item está disponible. Sin `ox_inventory` la firma digital sigue funcionando.

## Verificar la instalación

1. Escribe `vehicle-exchange-status` en la consola del servidor.
2. Comprueba la línea que devuelve.

```text
framework: qbx | garage: qbx_qb | billing: ledger | police: nb-police-creator | catalog: nb-carmanager | database: ready | dealerships: 0 | pending operations: 0
```

**Resultado:** el framework y el garaje muestran el recurso detectado y la base de datos dice `ready`. Después, entra al juego y escribe `/vehicle-exchange`: la tablet se abre en la pantalla de inicio.

## Actualizar

1. Sustituye la carpeta `nb-vehicle-exchange` por la versión nueva. Conserva `config/` si la has editado.
2. Reinicia el servidor. Las tablas nuevas se añaden solas y tus datos se mantienen.
3. Revisa el changelog por si una versión nueva pide ajustar algún valor de configuración.

## Desinstalar

1. Escribe `stop nb-vehicle-exchange` o borra su línea `ensure` del `server.cfg`.
2. Si no vas a volver a instalarlo, elimina sus tablas de la base de datos. Los vehículos y el dinero de los jugadores ya no dependen de este recurso.
3. Quita las líneas `add_ace` de `nb_vehicle_exchange.admin` si las habías añadido.
