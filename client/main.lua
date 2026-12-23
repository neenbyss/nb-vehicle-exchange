-- client/main.lua - bootstrap only.
NUI.initHandshake(function()
    return {
        brand = Config.Brand,
        help = Config.Help,
        admin = Config.Capabilities.admin,
        currency = Config.Business.currency,
        playerDistance = Config.Transfer.playerDistance,
    }
end)

CreateThread(function()
    InteractionModule.start()
    CreatorModule.start()
    ExhibitionModule.start()
end)
