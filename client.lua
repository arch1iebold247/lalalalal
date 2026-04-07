local function parseInt(v)
    return math.floor(tonumber(v) or 0)
end

local function callServer(method, ...)
    return lib.callback.await(("painel:%s"):format(method), false, ...)
end

cityName = GetConvar("cityName", "")
local cachedLang = nil

RegisterCommand("panel", function()
    TriggerServerEvent("painel:Open")
end)

-----------------------------------------------------------------------------------------------------------------------------------------
-- VARIABLES
-----------------------------------------------------------------------------------------------------------------------------------------
RegisterNetEvent("painel:OpenNew")
AddEventHandler("painel:OpenNew", function(Info)
    print("painel:OpenNew")
    local Ped = PlayerPedId()
    local Health = GetEntityHealth(Ped)
    if Health <= 100 then
        return
    end
    SendNUIMessage({
        action = 'openPainel',
        data = Info
    })
    SetNuiFocus(true, true)
    print(json.encode(Info))


    if GetResourceState("scripted_interactions") == "started" then
        pcall(function()
            exports.scripted_interactions:startScriptedInteraction("tablet")
        end)
    end

    local playerData = exports.qbx_core:GetPlayerData()
    local identifier = playerData and (playerData.citizenid or tostring(playerData.source)) or tostring(PlayerId())
    TriggerEvent('survey:set-kvp', 'already_entered_organization:'..identifier, true)
end)

--- Callback for hiring a player.
--- @param Data table - The data sent from the client, containing the passport ID.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("hire", function(Data, Callback)
    print("[DEBUG] - HIRE, Data: " .. json.encode(Data))
    local target = Data
    if type(Data) == "table" then
        target = Data.passport or Data.id or Data.source or Data.serverId
    end
    local Status = callServer("Hire", parseInt(target))
    print("[DEBUG] - Status, Data: ", tostring(Status))
    Callback(Status)
end)

--- Callback for sending farm data.
--- @param Data table - The data sent from the client, containing farm information.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("sendFarm", function(Data, Callback)
    print("[DEBUG] - SEND FARM, Data: " .. json.encode(Data))
    local Status = callServer("DeliverFarm", Data)
    Callback(Status)
end)

--- Callback for updating permissions.
--- @param Data table - The data sent from the client, containing passport and role information.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("updatePermission", function(Data, Callback)
    print("[DEBUG] - UPDATE PERMISSION, Data: " .. json.encode(Data))
    if Data and Data.passport then
        local Status = callServer("UpdatePermission", parseInt(Data.passport), parseInt(Data.role))
        Callback(Status)
    end
end)

--- Callback for updating team.
--- @param Data table - The data sent from the client, containing passport and team information.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("updateTeam", function(Data, Callback)
    print("[DEBUG] - UPDATE TEAM, Data: " .. json.encode(Data))
    if Data and Data.passport then
        local Status = callServer("UpdateTeam", parseInt(Data.passport), parseInt(Data.team))
        Callback(Status)
    end
end)

--- Callback for changing farm settings.
--- @param Data table - The data sent from the client, containing reward, daily, and perFarm information.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("changeMeta", function(Data, Callback)
    print("[DEBUG] - changeMeta, Data: " .. json.encode(Data))
    if Data and Data.reward then
        if Data.reward == "" or Data.reward == nil or Data.daily == "" or Data.daily == nil or Data.perFarm == "" or Data.perFarm == nil then
            return
        end
        callServer("UpdateFarmSettings", Data.reward or 0, Data.daily or 0, Data.perFarm or 0)
    end
end)

--- Callback for firing a player.
--- @param Data table - The data sent from the client, containing the passport ID.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("fire", function(Data, Callback)
    print("[DEBUG] - FIRE, Data: " .. json.encode(Data))
    local Status = callServer("Fire", Data)
    Callback(Status)
end)

--- Callback for marking the organization location.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("orgLocation", function(Data, Callback)
    callServer("MarkGroupCoords")
    Callback(true)
end)

--- Callback for opening the organization's Discord link.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("clickDiscord", function(Data, Callback)
    callServer("ClickGroupDiscord")
    Callback(true)
end)

--- Callback for saving male clothes for the organization.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("saveMale", function(Data, Callback)
    local customization = callServer("SaveUniform", Data.roleId, Data.gender, Data.customization)

    if not customization then
        return Callback(false)
    end

    TriggerEvent("skinshop:Apply", customization)
    Callback(true)
end)

--- Callback for saving female clothes for the organization.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("saveFemale", function(Data, Callback)
    local customization = callServer("SaveUniform", Data.roleId, Data.gender, Data.customization)

    if not customization then
        return Callback(false)
    end

    TriggerEvent("skinshop:Apply", customization)
    Callback(true)
end)

--- Callback for deleting male clothes.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("deleteMale", function(Data, Callback)
    print("[DEBUG] - deleteMale, Data: " .. json.encode(Data))
    Callback(true)
end)

--- Callback for deleting female clothes.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("deleteFemale", function(Data, Callback)
    print("[DEBUG] - deleteFemale, Data: " .. json.encode(Data))
    Callback(true)
end)

--- Callback for changing group settings.
--- @param Data table - The data sent from the client, containing color, banner, and radio information.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("changeSettings", function(Data, Callback)
    print("[DEBUG] - changeSettings, Data: " .. json.encode(Data))
    Callback(callServer("UpdateGroupSettings", Data.color, Data.banner, tonumber(Data.radio)))
end)

--- Callback for buying VIP.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("buyVip", function(Data, Callback)
    print("[DEBUG] - buyVip, Data: " .. json.encode(Data))
    Callback(true)
end)

--- Callback for sending an announcement.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("sendAnnounce", function(Data, Callback)
    print("[DEBUG] - sendAnnounce, Data: " .. json.encode(Data))
    callServer("UpdateAnnounce", Data)
    Callback(true)
end)

--- Callback for inserting a rating.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("clickRating", function(Data, Callback)
    print("[DEBUG] - clickRating, Data: " .. json.encode(Data))
    toggleNuiFrame(false)
    callServer("EvaluateOrganization")
    Callback(true)
end)

--- Callback for rescuing farm data.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("rescueFarm", function(Data, Callback)
    print("[DEBUG] - rescueFarm")
    callServer("RewardFarm")
    Callback(true)
end)

--- Callback for updating an announcement.
--- @param Data table - The data sent from the client.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("updateAnnounce", function(Data, Callback)
    print("[DEBUG] - updateAnnounce, Data: " .. json.encode(Data))
    Callback(true)
end)

--- Callback for applying a ban.
--- @param Data table - The data sent from the client, containing passport and reason information.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("applyBan", function(Data, Callback)
    print("[DEBUG] - applyBan, Data: " .. json.encode(Data))
    if Data.passport and Data.reason then
        local Status = callServer("InsertBanned", Data)
        Callback(Status)
    end
end)

--- Callback for removing a ban.
--- @param Data table - The data sent from the client, containing the passport ID.
--- @param Callback function - The callback function to return the result to the client.
RegisterNUICallback("removeBan", function(Data, Callback)
    callServer("RemoveBanned", Data)
    print("[DEBUG] - removeBan, Data: " .. json.encode(Data))
    Callback(true)
end)

exports('GetWearUniform', function()
    return callServer("WearUniform")
end)


--- Callback for setting clothes for the organization.
RegisterNUICallback('setCloth', function(Data, Callback)
    local customization = callServer("WearUniform")

    toggleNuiFrame(false)
    Callback(customization and true or false)
    exports["dynamic"]:wearUniform(customization)
    
end)

RegisterNUICallback('getServerHost', function(Data, Callback)
    local api_url = GetConvar("api_url", "")
    print("[DEBUG] - GET SERVER HOST, api_url: " .. api_url)
    if api_url == nil or api_url == "" then
        api_url = "127.0.0.1"
    end
    Callback(api_url)
end)

RegisterNUICallback("getTheme", function(_, cb)
    cb({
        tag = "default",
        isFromHookCache = false,
        logo = "https://example.com/logo.png",
        smallLogo = "https://example.com/small-logo.png",
        images = { background = "https://example.com/background.jpg" },
        colors = {
            main = {
                [50] = "#ff8f0026",
                [100] = "#ff8f0040",
                [200] = "#ff8f0080",
                [300] = "#ff8f00cc",
                [400] = "#ff8f00ff",
                [500] = "#ff8f00ff",
                [600] = "#ff8f00ff",
                [700] = "#ff8f00ff",
                [800] = "#ff8f00ff",
                [900] = "#ff8f00e6",
            }
        },
        borders = {
            main = {
                [100] = "1px solid rgba(255, 255, 255, 0.1)",
                [200] = "1px solid rgba(255, 255, 255, 0.2)",
                [300] = "1px solid rgba(255, 255, 255, 0.3)",
            }
        }
    })
end)

RegisterNUICallback("getLang", function(_, cb)
    if cachedLang then
        return cb(cachedLang)
    end

    local content = LoadResourceFile(GetCurrentResourceName(), "web/assets/index.e2c8a3dc.js")
    if not content or content == "" then
        return cb(nil)
    end

    local function prettify(s)
        s = tostring(s or "")
        s = s:gsub("_", " ")
        s = s:gsub("(%l)(%u)", "%1 %2")
        s = s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
        if #s == 0 then
            return s
        end
        return s:gsub("(%S)(%S*)", function(a, b)
            return a:upper() .. b:lower()
        end)
    end

    local lang = {}

    for key in content:gmatch('\"([a-zA-Z]+%.[a-zA-Z0-9_%.]+)\"') do
        if key:find("%.") then
            local parts = {}
            for p in key:gmatch("[^%.]+") do
                parts[#parts + 1] = p
            end

            local t = lang
            for i = 1, #parts - 1 do
                local k = parts[i]
                if type(t[k]) ~= "table" then
                    t[k] = {}
                end
                t = t[k]
            end
            t[parts[#parts]] = prettify(parts[#parts])
        else
            lang[key] = prettify(key)
        end
    end

    if next(lang) == nil then
        return cb(nil)
    end

    cachedLang = lang
    cb(lang)
end)

local function respondWithServer(callbackName, payload, cb)
    local ok, res = pcall(function()
        return lib.callback.await(callbackName, false, payload or {})
    end)
    if not ok then
        return cb({ data = {} })
    end
    cb(res or { data = {} })
end

RegisterNUICallback("get-home-info", function(data, cb)
    respondWithServer("painel:ui:get-home-info", data, cb)
end)

RegisterNUICallback("get-players", function(data, cb)
    respondWithServer("painel:ui:get-players", data, cb)
end)

RegisterNUICallback("update-players", function(data, cb)
    respondWithServer("painel:ui:update-players", data, cb)
end)

RegisterNUICallback("get-bank-info", function(data, cb)
    respondWithServer("painel:ui:get-bank-info", data, cb)
end)

RegisterNUICallback("get-banneds-info", function(data, cb)
    respondWithServer("painel:ui:get-banneds-info", data, cb)
end)

RegisterNUICallback("get-farm-ranking", function(data, cb)
    respondWithServer("painel:ui:get-farm-ranking", data, cb)
end)

RegisterNUICallback("get-farm-history", function(data, cb)
    respondWithServer("painel:ui:get-farm-history", data, cb)
end)

RegisterNUICallback("get-recruit-info", function(data, cb)
    respondWithServer("painel:ui:get-recruit-info", data, cb)
end)

--- Callback for entering the radio channel.
RegisterNUICallback('enterRadio', function(Data, Callback)
    print("[DEBUG] - ENTER RADIO")
    TriggerServerEvent("painel:EnterRadio")
    toggleNuiFrame(false)
    Callback(true)
end)

--- Callback for marking the organization's location.
RegisterNUICallback('orgLocation', function(Data, Callback)
    print("[DEBUG] - ORG LOCATION")
    toggleNuiFrame(false)
    Callback(true)
end)

--- Toggle the NUI frame visibility.
--- @param shouldShow boolean - Whether to show or hide the NUI frame.
function toggleNuiFrame(shouldShow)
    SetNuiFocus(shouldShow, shouldShow)
    SendReactMessage('setVisible', shouldShow)
    if not shouldShow then
        TriggerEvent("hud:Active", true)
    end
end

--- Send a message to the NUI frame.
--- @param action string - The action to perform.
--- @param data table - The data to send with the action.
function SendReactMessage(action, data)
    SendNUIMessage({
        action = action,
        data = data
    })
end

RegisterNUICallback('hideFrame', function(_, cb)

    if GetResourceState("scripted_interactions") == "started" then
        pcall(function()
            if exports.scripted_interactions:isRunningScriptedInteraction("tablet") then
                exports.scripted_interactions:stopScriptedInteraction()
            end
        end)
    end

    toggleNuiFrame(false)
    cb({})
end)

--- Callback para obter lista de uniformes
--- Retorna: Array de uniformes no formato [{roleId, roleName, roleNumber, male, female}]
RegisterNUICallback("getUniforms", function(Data, Callback)
    Callback(callServer("GetUniforms"))
end)

--- Callback para resetar preset de uniforme
--- Envia: {roleId: number, gender: "male"|"female"}
RegisterNUICallback("resetUniformPreset", function(Data, Callback)
    toggleNuiFrame(false)

    local model = Data.gender == 'male' and `mp_m_freemode_01` or `mp_f_freemode_01`

    local skinshopData = {
        flags = eSkinshopOpenFlags.TEMPORARY_CUSTOMIZATION,
        customModel = model,
        callback = function(cloth)
            ExecuteCommand(_t("painel.Command"))
                
            if not next(cloth) then
                return Callback(false)
            end

            print(json.encode(Data))
                
            Callback(callServer("SaveUniform", Data.roleId, Data.gender, cloth))
        end
    }

    TriggerEvent("skinshop:open-with-flags", skinshopData)
end)

RegisterNUICallback("updateUniforms", function(_, cb)
    cb(true)
end)

RegisterNetEvent("painel:Notify")
AddEventHandler("painel:Notify", function(Table)
    print("painel:Notify >> ", json.encode(Table, {indent = true}))
    SendNUIMessage({
        action = 'Notify',
        data = Table
    })
end)

RegisterNetEvent("painel:MarkCoords")
AddEventHandler("painel:MarkCoords", function(coords)
    if type(coords) ~= "table" then
        return
    end
    if coords.x ~= nil and coords.y ~= nil then
        SetNewWaypoint(tonumber(coords.x) + 0.0, tonumber(coords.y) + 0.0)
    end
end)

RegisterNetEvent("painel:OpenUrl")
AddEventHandler("painel:OpenUrl", function(url)
    if type(url) ~= "string" or url == "" then
        return
    end
    if lib and lib.openUrl then
        lib.openUrl(url)
    end
end)
