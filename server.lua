Painel = Painel or {}
PainelInternal = PainelInternal or {}

local function getCorePlayer(src)
    if GetResourceState("qbx_core") == "started" then
        local ok, player = pcall(function()
            return exports.qbx_core:GetPlayer(src)
        end)
        return ok and player or nil
    end
    if GetResourceState("qb-core") == "started" then
        local QBCore = exports["qb-core"]:GetCoreObject()
        return QBCore.Functions.GetPlayer(src)
    end
    return nil
end

local function dbQuery(query, params)
    if MySQL and MySQL.query and MySQL.query.await then
        return MySQL.query.await(query, params or {})
    end

    local p = promise.new()
    MySQL.query(query, params or {}, function(result)
        p:resolve(result)
    end)
    return Citizen.Await(p)
end

local function dbExec(query, params)
    if MySQL and MySQL.update and MySQL.update.await then
        return MySQL.update.await(query, params or {})
    end

    local p = promise.new()
    if MySQL and MySQL.update then
        MySQL.update(query, params or {}, function(result)
            p:resolve(result)
        end)
    else
        MySQL.query(query, params or {}, function(result)
            p:resolve(result)
        end)
    end
    return Citizen.Await(p)
end

local function dbInsert(query, params)
    if MySQL and MySQL.insert and MySQL.insert.await then
        return MySQL.insert.await(query, params or {})
    end

    local p = promise.new()
    MySQL.insert(query, params or {}, function(result)
        p:resolve(result)
    end)
    return Citizen.Await(p)
end

PainelInternal.dbQuery = dbQuery
PainelInternal.dbExec = dbExec
PainelInternal.dbInsert = dbInsert

local function resolveGangInfo(src)
    local gang = nil

    local player = getCorePlayer(src)
    if player and player.PlayerData then
        gang = player.PlayerData.gang
    end

    if not gang and GetResourceState("qbx_core") == "started" then
        local ok, data = pcall(function()
            return exports.qbx_core:GetPlayerData(src)
        end)
        if ok and type(data) == "table" then
            gang = data.gang
        end
    end

    if not gang then
        local ok, p = pcall(function()
            return Player(src)
        end)
        if ok and p and p.state then
            gang = p.state.gang
        end
    end

    if type(gang) ~= "table" then
        return nil
    end

    local name = type(gang.name) == "string" and gang.name or nil
    local label = type(gang.label) == "string" and gang.label or nil

    if (not name or name == "") and label and GetResourceState("qbx_core") == "started" then
        local ok, gangs = pcall(function()
            return exports.qbx_core:GetGangs()
        end)
        if ok and type(gangs) == "table" then
            for gangName, g in pairs(gangs) do
                if type(g) == "table" and g.label == label then
                    name = gangName
                    break
                end
            end
        end
    end

    if (not label or label == "") and name then
        label = name
    end

    if not name or name == "" or name == "none" then
        return nil
    end
    if not label or label == "" or label == "none" then
        return nil
    end

    return { name = name, label = label }
end

local function getUserOrganization(src)
    local info = resolveGangInfo(src)
    return info and info.label or nil
end

local function getOrCreateGroupRow(groupName)
    local rows = dbQuery("SELECT * FROM painel_groups WHERE name = ? LIMIT 1", { groupName })
    local row = rows and rows[1] or nil

    if row then
        return row
    end

    local city = GetConvar("cityName", "")
    dbInsert(
        "INSERT INTO painel_groups (name, city, banner, color, radio, announce, max_amount) VALUES (?, ?, ?, ?, ?, ?, ?)",
        { groupName, city, "", "200, 25, 25", 0, "", 500 }
    )

    rows = dbQuery("SELECT * FROM painel_groups WHERE name = ? LIMIT 1", { groupName })
    return rows and rows[1] or nil
end

local function isLeader(user_id, groupName, groupId)
    local player = getCorePlayer(user_id)
    local gang = player and player.PlayerData and player.PlayerData.gang or nil
    return gang and gang.grade and gang.grade.isboss == true or false
end

PainelInternal.getUserOrganization = getUserOrganization
PainelInternal.getUserGangInfo = resolveGangInfo
PainelInternal.getUserGangName = function(src)
    local info = resolveGangInfo(src)
    return info and info.name or nil
end
PainelInternal.getOrCreateGroupRow = getOrCreateGroupRow
PainelInternal.isLeader = isLeader
PainelInternal.getCorePlayer = getCorePlayer

local function sendPanelNotify(src, title, message, ntype)
    TriggerClientEvent("painel:Notify", src, {
        title = title,
        message = message,
        type = ntype or "info",
    })
end

PainelInternal.notify = sendPanelNotify

local function openPanel(src)
    local user_id = src
    if not user_id then
        return
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        sendPanelNotify(src, _t("painel.title"), _t("farm.noOrganization"), "error")
        return
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow then
        sendPanelNotify(src, _t("painel.title"), "DB error.", "error")
        return
    end

    local permissions = {}
    if isLeader(user_id, groupName, tonumber(groupRow.id)) then
        permissions = { "changeSettings" }
    end

    TriggerClientEvent("painel:OpenNew", src, {
        passport = src,
        groupId = tonumber(groupRow.id),
        cityId = groupRow.city ~= "" and groupRow.city or GetConvar("cityName", ""),
        maxAmount = tonumber(groupRow.max_amount) or 500,
        permissions = permissions,
        settings = {
            banner = groupRow.banner or "",
            color = groupRow.color or "200, 25, 25",
            radio = tonumber(groupRow.radio) or 0,
        },
        announce = groupRow.announce or "",
    })
end

RegisterCommand(_t("command.painel"), function(source)
    openPanel(source)
end)

local function getPlayerGangGrade(src)
    local player = getCorePlayer(src)
    local gang = player and player.PlayerData and player.PlayerData.gang or nil
    local grade = gang and gang.grade or nil
    if type(grade) == "table" then
        return tonumber(grade.level) or tonumber(grade.grade) or tonumber(grade.id) or 0
    end
    return tonumber(grade) or 0
end

local function normalizeDiscordUrl(raw)
    if type(raw) ~= "string" then
        return nil
    end
    local url = raw:gsub("^%s+", ""):gsub("%s+$", "")
    if url == "" then
        return nil
    end
    local lowered = url:lower()
    if lowered == "off" or lowered == "remove" or lowered == "clear" then
        return ""
    end
    if lowered:find("^discord%.gg/") then
        url = "https://" .. url
        lowered = url:lower()
    end
    if lowered:find("^https?://discord%.gg/") or lowered:find("^https?://(www%.)?discord%.com/invite/") then
        return url
    end
    return nil
end

RegisterCommand("paneldiscord", function(source, args)
    local src = source
    if not src or src <= 0 then
        return
    end

    local groupName = getUserOrganization(src)
    if not groupName then
        sendPanelNotify(src, _t("discord.title"), _t("discord.noOrganization"), "error")
        return
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow then
        return
    end

    local grade = getPlayerGangGrade(src)
    if grade ~= 0 and not isLeader(src, groupName, tonumber(groupRow.id)) then
        sendPanelNotify(src, _t("discord.title"), _t("settings.noPermission"), "error")
        return
    end

    local urlArg = table.concat(args or {}, " ")
    local url = normalizeDiscordUrl(urlArg)
    if url == nil then
        sendPanelNotify(src, _t("discord.title"), "Use: /paneldiscord https://discord.gg/SEUCONVITE (or /paneldiscord off)", "error")
        return
    end

    dbExec("UPDATE painel_groups SET discord = ? WHERE id = ?", { url, tonumber(groupRow.id) })

    if url == "" then
        sendPanelNotify(src, _t("discord.title"), "Discord removido do painel.", "success")
    else
        sendPanelNotify(src, _t("discord.title"), "Discord vinculado no painel.", "success")
    end
end, false)

RegisterNetEvent("painel:Open")
AddEventHandler("painel:Open", function()
    openPanel(source)
end)

AddEventHandler("onResourceStart", function(resourceName)
    if resourceName ~= GetCurrentResourceName() then
        return
    end
end)

function Painel.UpdateGroupSettings(src, color, banner, radio)
    local user_id = src
    if not user_id then
        return false
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        return false
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow then
        return false
    end

    local groupId = tonumber(groupRow.id)
    if not isLeader(user_id, groupName, groupId) then
        sendPanelNotify(src, _t("settings.title"), _t("settings.noPermission"), "error")
        return false
    end

    local c = tostring(color or groupRow.color or "200, 25, 25")
    local b = tostring(banner or groupRow.banner or "")
    local r = tonumber(radio) or 0

    dbExec("UPDATE painel_groups SET color = ?, banner = ?, radio = ? WHERE id = ?", { c, b, r, groupId })
    sendPanelNotify(src, _t("settings.title"), _t("settings.changed"), "success")
    return true
end

function Painel.UpdateAnnounce(src, data)
    local user_id = src
    if not user_id then
        return false
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        return false
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow then
        return false
    end

    local groupId = tonumber(groupRow.id)
    if not isLeader(user_id, groupName, groupId) then
        sendPanelNotify(src, _t("announce.title"), _t("announce.noPermission"), "error")
        return false
    end

    local announce = ""
    if type(data) == "string" then
        announce = data
    elseif type(data) == "table" and type(data.announce) == "string" then
        announce = data.announce
    end

    dbExec("UPDATE painel_groups SET announce = ? WHERE id = ?", { announce, groupId })
    sendPanelNotify(src, _t("announce.title"), _t("announce.changed"), "success")
    return true
end

function Painel.GetUniforms(src)
    local user_id = src
    if not user_id then
        return {}
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        return {}
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow then
        return {}
    end

    local groupId = tonumber(groupRow.id)
    local roles = {
        { roleId = 0, roleName = "#00", roleNumber = 0 },
        { roleId = 1, roleName = "#01", roleNumber = 1 },
        { roleId = 2, roleName = "#02", roleNumber = 2 },
        { roleId = 3, roleName = "#03", roleNumber = 3 },
        { roleId = 4, roleName = "#04", roleNumber = 4 },
        { roleId = 5, roleName = "#05", roleNumber = 5 },
    }

    local uniforms = dbQuery("SELECT role_id, gender, customization FROM painel_uniforms WHERE group_id = ?", { groupId }) or {}
    local byRole = {}
    for _, u in ipairs(uniforms) do
        local rid = tonumber(u.role_id) or 0
        byRole[rid] = byRole[rid] or { male = nil, female = nil }
        if u.gender == "male" then
            byRole[rid].male = u.customization
        elseif u.gender == "female" then
            byRole[rid].female = u.customization
        end
    end

    local out = {}
    for _, role in ipairs(roles) do
        local entry = {
            roleId = role.roleId,
            roleName = role.roleName,
            roleNumber = role.roleNumber,
            male = byRole[role.roleId] and byRole[role.roleId].male ~= nil or false,
            female = byRole[role.roleId] and byRole[role.roleId].female ~= nil or false,
        }
        out[#out + 1] = entry
    end

    return out
end

function Painel.SaveUniform(src, roleId, gender, customization)
    local user_id = src
    if not user_id then
        return false
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        return false
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow then
        return false
    end

    local groupId = tonumber(groupRow.id)
    if not isLeader(user_id, groupName, groupId) then
        sendPanelNotify(src, _t("clothes.title"), _t("settings.noPermission"), "error")
        return false
    end

    local rid = tonumber(roleId) or 0
    local g = gender == "female" and "female" or "male"
    local payload = customization

    if type(payload) ~= "table" then
        return false
    end

    local jsonPayload = json.encode(payload)
    dbExec(
        "INSERT INTO painel_uniforms (group_id, role_id, gender, customization) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE customization = VALUES(customization)",
        { groupId, rid, g, jsonPayload }
    )

    sendPanelNotify(src, _t("uniform.save.title"), _t("uniform.save.description"), "success")
    return payload
end

function Painel.WearUniform(src)
    local user_id = src
    if not user_id then
        return nil
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        return nil
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow then
        return nil
    end

    local groupId = tonumber(groupRow.id)
    local player = getCorePlayer(src)
    local roleId = player and player.PlayerData and player.PlayerData.gang and tonumber(player.PlayerData.gang.grade.level) or 0

    local rows = dbQuery(
        "SELECT gender, customization FROM painel_uniforms WHERE group_id = ? AND role_id = ?",
        { groupId, roleId }
    ) or {}

    for _, r in ipairs(rows) do
        if r.gender == "male" and r.customization then
            return json.decode(r.customization)
        end
    end

    for _, r in ipairs(rows) do
        if r.gender == "female" and r.customization then
            return json.decode(r.customization)
        end
    end

    return nil
end

function Painel.MarkGroupCoords(src)
    local user_id = src
    if not user_id then
        return false
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        return false
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow or not groupRow.coords or groupRow.coords == "" then
        return false
    end

    local coords = json.decode(groupRow.coords)
    if not coords or not coords.x or not coords.y then
        return false
    end

    TriggerClientEvent("painel:MarkCoords", src, coords)
    return true
end

function Painel.ClickGroupDiscord(src)
    local user_id = src
    if not user_id then
        return false
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        sendPanelNotify(src, _t("discord.title"), _t("discord.noOrganization"), "error")
        return false
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow or not groupRow.discord or groupRow.discord == "" then
        sendPanelNotify(src, _t("discord.title"), _t("discord.notSet"), "error")
        return false
    end

    TriggerClientEvent("painel:OpenUrl", src, groupRow.discord)
    sendPanelNotify(src, _t("discord.title"), _t("discord.opened"), "success")
    return true
end

function Painel.EvaluateOrganization(src)
    local user_id = src
    if not user_id then
        return false
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        sendPanelNotify(src, _t("rating.title"), _t("rating.noOrganization"), "error")
        return false
    end

    sendPanelNotify(src, _t("rating.title"), _t("rating.thankYou"), "success")
    return true
end

RegisterNetEvent("painel:EnterRadio")
AddEventHandler("painel:EnterRadio", function()
    local src = source
    local user_id = src
    if not user_id then
        return
    end

    local groupName = getUserOrganization(user_id)
    if not groupName then
        return
    end

    local groupRow = getOrCreateGroupRow(groupName)
    if not groupRow then
        return
    end

    local channel = tonumber(groupRow.radio) or 0
    if channel <= 0 then
        return
    end

    if GetResourceState("pma-voice") == "started" then
        pcall(function()
            exports["pma-voice"]:setPlayerRadio(src, channel)
        end)
        return
    end

    TriggerClientEvent("pma-voice:setRadioChannel", src, channel)
end)

lib.callback.register("painel:UpdateGroupSettings", function(source, color, banner, radio)
    return Painel.UpdateGroupSettings(source, color, banner, radio)
end)

lib.callback.register("painel:UpdateAnnounce", function(source, data)
    return Painel.UpdateAnnounce(source, data)
end)

lib.callback.register("painel:GetUniforms", function(source)
    return Painel.GetUniforms(source)
end)

lib.callback.register("painel:SaveUniform", function(source, roleId, gender, customization)
    return Painel.SaveUniform(source, roleId, gender, customization)
end)

lib.callback.register("painel:WearUniform", function(source)
    return Painel.WearUniform(source)
end)

lib.callback.register("painel:MarkGroupCoords", function(source)
    return Painel.MarkGroupCoords(source)
end)

lib.callback.register("painel:ClickGroupDiscord", function(source)
    return Painel.ClickGroupDiscord(source)
end)

lib.callback.register("painel:EvaluateOrganization", function(source)
    return Painel.EvaluateOrganization(source)
end)

local function ensureGroupBankRow(groupId)
    dbExec(
        "INSERT INTO painel_group_bank (group_id, amount) VALUES (?, 0) ON DUPLICATE KEY UPDATE amount = amount",
        { groupId }
    )
end

local function getGroupBankBalance(groupId)
    ensureGroupBankRow(groupId)
    local rows = dbQuery("SELECT amount FROM painel_group_bank WHERE group_id = ? LIMIT 1", { groupId }) or {}
    local row = rows[1]
    return row and tonumber(row.amount) or 0
end

local function setGroupBankBalance(groupId, amount)
    ensureGroupBankRow(groupId)
    local v = math.floor(tonumber(amount) or 0)
    if v < 0 then
        v = 0
    end
    dbExec("UPDATE painel_group_bank SET amount = ? WHERE group_id = ?", { v, groupId })
    return v
end

PainelInternal.getGroupBankBalance = getGroupBankBalance
PainelInternal.setGroupBankBalance = setGroupBankBalance

local function getPlayerName(src)
    local player = getCorePlayer(src)
    if not player or not player.PlayerData then
        return ("ID %s"):format(src)
    end
    local charinfo = player.PlayerData.charinfo
    if charinfo and charinfo.firstname and charinfo.lastname then
        return ("%s %s"):format(charinfo.firstname, charinfo.lastname)
    end
    return player.PlayerData.name or ("ID %s"):format(src)
end

local function getGangGrades(gangName)
    local out = {}

    if GetResourceState("qbx_core") == "started" then
        local ok, gangs = pcall(function()
            return exports.qbx_core:GetGangs()
        end)
        if ok and type(gangs) == "table" and type(gangs[gangName]) == "table" and type(gangs[gangName].grades) == "table" then
            for gradeId, grade in pairs(gangs[gangName].grades) do
                local n = tonumber(gradeId) or 0
                out[#out + 1] = {
                    roleId = n,
                    roleNumber = n,
                    roleName = ("#%02d"):format(n),
                }
            end
        end
    end

    if #out == 0 then
        for i = 0, 6 do
            out[#out + 1] = { roleId = i, roleNumber = i, roleName = ("#%02d"):format(i) }
        end
    end

    table.sort(out, function(a, b)
        return (a.roleId or 0) < (b.roleId or 0)
    end)

    return out
end

local function getOnlineGangMembers(gangName)
    local members = {}
    for _, srcStr in ipairs(GetPlayers()) do
        local src = tonumber(srcStr)
        local player = src and getCorePlayer(src) or nil
        local gang = player and player.PlayerData and player.PlayerData.gang or nil
        if gang and gang.name == gangName then
            members[#members + 1] = {
                passport = src,
                name = getPlayerName(src),
                experience = 0,
                online = true,
                timePlayed = "",
                enterAt = "",
                lastLogin = "",
                role = gang.grade and gang.grade.level or 0,
                type = gang.grade and gang.grade.level or 0,
            }
        end
    end

    table.sort(members, function(a, b)
        if (a.role or 0) == (b.role or 0) then
            return (a.passport or 0) < (b.passport or 0)
        end
        return (a.role or 0) < (b.role or 0)
    end)

    return members
end

local function buildHomeData(src, gangName, groupRow)
    local members = getOnlineGangMembers(gangName)
    local leaders = {}

    for _, m in ipairs(members) do
        local player = getCorePlayer(m.passport)
        local gang = player and player.PlayerData and player.PlayerData.gang or nil
        if gang and gang.grade and gang.grade.isboss == true then
            leaders[#leaders + 1] = { passport = m.passport, name = m.name, role = ("#%02d"):format(m.role or 0) }
        end
    end

    local allowedTypes = type(farmGroupConfig) == "table" and farmGroupConfig[gangName] or nil
    local chosenType = type(allowedTypes) == "table" and allowedTypes[1] or nil
    local farmItems = type(farmConfig) == "table" and chosenType and farmConfig[chosenType] or {}

    local bankAmount = getGroupBankBalance(tonumber(groupRow.id))

    return {
        rankTime = {
            rank = {},
            player = { passport = src, tracking = 0, name = getPlayerName(src), position = 0, time = "" },
        },
        farm = {
            rank = 0,
            rewarded = false,
            farmType = 0,
            farmDelivered = 0,
            days = { 0, 0, 0, 0, 0, 0, 0 },
            total = 0,
        },
        group = {
            name = gangName,
            level = 1,
            legal = true,
            totalMembers = #members,
            totalOnline = #members,
            rate = "0.0",
            totalRate = 0,
            farmGoal = tonumber(groupRow.farm_goal) or 0,
            farmGoalPayment = tonumber(groupRow.farm_goal_payment) or 0,
            farmConfig = farmItems,
            farmPrice = tonumber(groupRow.farm_price) or 0,
            bankAmount = bankAmount,
        },
        leaders = leaders,
    }
end

lib.callback.register("painel:ui:get-home-info", function(source, payload)
    local gangName = getUserOrganization(source)
    if not gangName then
        return { data = {} }
    end
    local groupRow = getOrCreateGroupRow(gangName)
    if not groupRow then
        return { data = {} }
    end
    return { data = buildHomeData(source, gangName, groupRow) }
end)

lib.callback.register("painel:ui:get-players", function(source, payload)
    local gangName = getUserOrganization(source)
    if not gangName then
        return { data = { playerInfo = {}, orgPositions = {} } }
    end
    return {
        data = {
            playerInfo = getOnlineGangMembers(gangName),
            orgPositions = getGangGrades(gangName),
        }
    }
end)

lib.callback.register("painel:ui:update-players", function(source, payload)
    local gangName = getUserOrganization(source)
    if not gangName then
        return { data = { playerInfo = {} } }
    end
    return { data = { playerInfo = getOnlineGangMembers(gangName) } }
end)

lib.callback.register("painel:ui:get-bank-info", function(source, payload)
    local gangName = getUserOrganization(source)
    if not gangName then
        return { data = { total = 0, info = {} } }
    end
    local groupRow = getOrCreateGroupRow(gangName)
    if not groupRow then
        return { data = { total = 0, info = {} } }
    end
    return { data = { total = getGroupBankBalance(tonumber(groupRow.id)), info = {} } }
end)

lib.callback.register("painel:ui:get-banneds-info", function(source, payload)
    local gangName = getUserOrganization(source)
    if not gangName then
        return { data = {} }
    end
    local groupRow = getOrCreateGroupRow(gangName)
    if not groupRow then
        return { data = {} }
    end
    local groupId = tonumber(groupRow.id)
    local rows = dbQuery("SELECT passport, reason, created_at FROM painel_bans WHERE group_id = ? ORDER BY created_at DESC LIMIT 200", { groupId }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local pid = tonumber(r.passport) or 0
        out[#out + 1] = {
            member = { passport = pid, name = getPlayerName(pid) },
            reason = r.reason or "",
            date = r.created_at and tostring(r.created_at) or "",
        }
    end
    return { data = out }
end)

lib.callback.register("painel:ui:get-farm-ranking", function(source, payload)
    local gangName = getUserOrganization(source)
    if not gangName then
        return { data = {} }
    end
    local groupRow = getOrCreateGroupRow(gangName)
    if not groupRow then
        return { data = {} }
    end
    local groupId = tonumber(groupRow.id)
    local rows = dbQuery(
        "SELECT passport, COALESCE(SUM(delivered), 0) AS total FROM painel_farm_deliveries WHERE group_id = ? GROUP BY passport ORDER BY total DESC LIMIT 100",
        { groupId }
    ) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local pid = tonumber(r.passport) or 0
        out[#out + 1] = {
            passport = pid,
            name = getPlayerName(pid),
            total = tonumber(r.total) or 0,
            days = { 0, 0, 0, 0, 0, 0, 0 },
            amount = {},
        }
    end
    return { data = out }
end)

lib.callback.register("painel:ui:get-farm-history", function(source, payload)
    local gangName = getUserOrganization(source)
    if not gangName then
        return { data = {} }
    end
    local groupRow = getOrCreateGroupRow(gangName)
    if not groupRow then
        return { data = {} }
    end
    local groupId = tonumber(groupRow.id)
    local rows = dbQuery(
        "SELECT passport, farm_type, delivered, delivered_at FROM painel_farm_deliveries WHERE group_id = ? ORDER BY delivered_at DESC LIMIT 200",
        { groupId }
    ) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local pid = tonumber(r.passport) or 0
        out[#out + 1] = {
            passport = pid,
            name = getPlayerName(pid),
            farmType = r.farm_type or "",
            total = tonumber(r.delivered) or 0,
            days = { 0, 0, 0, 0, 0, 0, 0 },
            amount = {},
        }
    end
    return { data = out }
end)

lib.callback.register("painel:ui:get-recruit-info", function(source, payload)
    return { data = { ranking = {}, history = {} } }
end)

