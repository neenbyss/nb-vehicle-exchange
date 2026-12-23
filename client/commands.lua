-- client/commands.lua - rebindable keys for the tablet and the nearby-player offer.
lib.addKeybind({
    name = ('%s_open'):format(cache.resource),
    description = L('keybinds.open'),
    defaultKey = 'F7',
    onPressed = function()
        NUI.open('player')
    end,
})

lib.addKeybind({
    name = ('%s_offer'):format(cache.resource),
    description = L('keybinds.offer'),
    defaultKey = 'F8',
    onPressed = function()
        InteractionModule.offerToNearest()
    end,
})
