exports('GetApiVersion', function() return 1 end)
exports('OpenPanel', function(view, context) return NUI.open(view, context) end)
exports('ClosePanel', function() return NUI.close() end)
exports('IsPanelOpen', function() return NUI.isOpen() end)
