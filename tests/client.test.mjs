// Client world modules (showroom and slot placement) with fake natives under fengari.
import test from 'node:test';
import { readFile } from 'node:fs/promises';
import { lua, lauxlib, lualib, to_luastring, to_jsstring } from 'fengari';

const PRELUDE = `
function assertEq(actual, expected, label)
  if actual ~= expected then
    error(string.format('%s: expected %s, got %s', tostring(label), tostring(expected), tostring(actual)), 2)
  end
end

Config = { Business = { currency = '$' }, Transfer = {} }
cache = { ped = 1, resource = 'nb-vehicle-exchange' }
function L(key) return key end
Rules = { conditionBucket = function() return 'good' end }
function vec3(x, y, z) return { x = x, y = y, z = z } end

Entities, Zones, Points, Threads, Messages, Cleanups = {}, {}, {}, {}, {}, {}
Focus, PanelOpen, OnModelLoad = true, true, nil
local nextEntity = 100
function CreateVehicle() nextEntity = nextEntity + 1; Entities[nextEntity] = true; return nextEntity end
function DoesEntityExist(entity) return Entities[entity] == true end
function DeleteEntity(entity) Entities[entity] = nil end
function IsModelAVehicle(model) return model ~= 'not_a_car' end
function IsEntityDead() return false end
function GetEntityHeading() return 0.0 end
function GetEntityCoords() return { x = 0, y = 0, z = 0 } end
function GetGameplayCamRot() return { x = 0, y = 0, z = 0 } end
function StartExpensiveSynchronousShapeTestLosProbe() return 1 end
function GetShapeTestResult() return 2, 1, { x = 3, y = 4, z = 5 }, { x = 0, y = 0, z = 1 } end
for _, name in ipairs({ 'SetEntityAsMissionEntity', 'FreezeEntityPosition', 'SetVehicleDoorsLocked', 'SetVehicleCanBeTargetted',
  'SetEntityInvincible', 'SetVehicleEngineOn', 'SetModelAsNoLongerNeeded', 'SetVehicleBodyHealth', 'SetVehicleEngineHealth',
  'RegisterNetEvent', 'AddEventHandler', 'TriggerServerEvent' }) do
  _G[name] = function() end
end
function CreateThread(fn) Threads[#Threads + 1] = fn end
function RunThreads() local queued = Threads; Threads = {}; for _, fn in ipairs(queued) do fn() end end

lib = {
  requestModel = function() if OnModelLoad then OnModelLoad() end end,
  points = { new = function(data)
    local point = { coords = data.coords, removed = false }
    function point:remove() self.removed = true end
    Points[#Points + 1] = point
    return point
  end },
}
Target = {
  addBoxZone = function(id) Zones[id] = true end,
  remove = function(id) Zones[id] = nil end,
  removeAll = function() Zones = {} end,
}
NUI = {
  isOpen = function() return PanelOpen end,
  setFocus = function(focus) Focus = focus end,
  send = function(_, data) Messages[#Messages + 1] = data end,
  open = function() end,
}
Lifecycle = { OnCleanup = function(fn) Cleanups[#Cleanups + 1] = fn end }

function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
function livePoints() local n = 0; for _, p in ipairs(Points) do if not p.removed then n = n + 1 end end; return n end
function dealerData(id)
  return { id = id, name = 'Dealer ' .. id, attention = { x = id, y = 0, z = 0 },
    slots = { { slotId = id * 10, inventoryId = id * 100, coords = { x = id, y = 1, z = 0 }, vehicle = { model = 'adder' } } } }
end
Exhibition = { dealers = { dealerData(1), dealerData(2) } }
Rpc = { request = function() return { success = true, data = Exhibition } end }
`;

async function withClient(fn) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const run = (code, chunkName = 'chunk') => {
    const status = lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring(chunkName));
    if (status !== lua.LUA_OK) throw new Error(`${chunkName}: ${to_jsstring(lua.lua_tostring(L, -1))}`);
    const result = lua.lua_pcall(L, 0, 0, 0);
    if (result !== lua.LUA_OK) throw new Error(`${chunkName}: ${to_jsstring(lua.lua_tostring(L, -1))}`);
  };
  try {
    run(PRELUDE, 'prelude');
    for (const file of ['client/modules/interaction.lua', 'client/modules/exhibition.lua', 'client/modules/creator.lua']) {
      run(await readFile(file, 'utf8'), file);
    }
    await fn(run);
  } finally {
    lua.lua_close(L);
  }
}

test('showroom: leaving one dealership keeps the others and it spawns again on return', async () => {
  await withClient((run) => {
    run(`
      ExhibitionModule.start()
      assertEq(livePoints(), 2, 'one area per dealership')
      Points[1]:onEnter(); RunThreads()
      Points[2]:onEnter(); RunThreads()
      assertEq(count(Entities), 2, 'both showrooms populated')
      Points[1]:onExit()
      assertEq(count(Entities), 1, 'only the left showroom is cleared')
      assertEq(livePoints(), 2, 'areas survive leaving')
      Points[1]:onEnter(); RunThreads()
      assertEq(count(Entities), 2, 'spawns again on return')
    `);
  });
});

test('showroom: a refresh replaces areas and attention points without duplicating them', async () => {
  await withClient((run) => {
    run(`
      ExhibitionModule.start()
      Points[1]:onEnter(); RunThreads()
      Exhibition = { dealers = { dealerData(2) } }
      ExhibitionModule.refresh()
      assertEq(livePoints(), 1, 'old areas removed')
      assertEq(count(Entities), 0, 'old display vehicles deleted')
      assertEq(Zones['dealer_attention:1'], nil, 'removed dealership loses its attention point')
      assertEq(Zones['dealer_attention:2'], true, 'remaining dealership keeps it')
    `);
  });
});

test('showroom: leaving while a model loads does not strand a vehicle', async () => {
  await withClient((run) => {
    run(`
      ExhibitionModule.start()
      OnModelLoad = function() Points[1]:onExit() end
      Points[1]:onEnter(); RunThreads()
      assertEq(count(Entities), 0, 'nothing spawned after leaving')
    `);
  });
});

test('placement: an invalid model reports failure and keeps the panel', async () => {
  await withClient((run) => {
    run(`
      local result = CreatorModule.startPlacement('not_a_car')
      assertEq(result.success, false, 'rejected')
      assertEq(result.error, 'invalid_model', 'error code')
      assertEq(CreatorModule.isPlacing(), false, 'not placing')
      assertEq(Focus, true, 'focus kept')
    `);
  });
});

test('placement: closing while the model loads leaves no preview and no lost focus', async () => {
  await withClient((run) => {
    run(`
      OnModelLoad = function() CreatorModule.cancelPlacement() end
      local result = CreatorModule.startPlacement('adder')
      assertEq(result.error, 'placement_cancelled', 'cancelled')
      assertEq(count(Entities), 0, 'no orphan preview')
      assertEq(#Threads, 0, 'no placement loop')
      assertEq(Focus, true, 'focus untouched')
    `);
  });
});

test('placement: confirming returns the ground position, not the surface normal', async () => {
  await withClient((run) => {
    run(`
      local moved
      function SetEntityCoordsNoOffset(_, x, y, z) moved = { x = x, y = y, z = z } end
      function GetEntityCoords() return moved or { x = 0, y = 0, z = 0 } end
      function DisableAllControlActions() end
      function EnableControlAction() end
      function IsDisabledControlPressed() return false end
      function IsDisabledControlJustPressed(_, control) return control == 51 end
      function SetEntityHeading() end
      function SetVehicleOnGroundProperly() end
      function Wait() end
      assertEq(CreatorModule.startPlacement('adder').success, true, 'started')
      assertEq(Focus, false, 'focus released to the world')
      RunThreads()
      local message = Messages[#Messages]
      assertEq(message.ok, true, 'confirmed')
      assertEq(message.coords.x, 3, 'x from the hit point')
      assertEq(message.coords.z, 5, 'z from the hit point')
      assertEq(count(Entities), 0, 'preview removed')
      assertEq(Focus, true, 'focus restored')
    `);
  });
});
