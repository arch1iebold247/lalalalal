Painel = Painel or {}
PainelInternal = PainelInternal or {}

local function isBanned(groupId, passport)
    local rows = PainelInternal.dbQuery(
        "SELECT 1 FROM painel_bans WHERE group_id = ? AND passport = ? LIMIT 1",
        { groupId, passport }
    )
    return rows and rows[1] ~= nil
end

local function getGangContext(src)
    local gangInfo = PainelInternal.getUserGangInfo and PainelInternal.getUserGangInfo(src) or nil
    local groupName = gangInfo and gangInfo.label or PainelInternal.getUserOrganization(src)
    local gangName = gangInfo and gangInfo.name or (PainelInternal.getUserGangName and PainelInternal.getUserGangName(src) or nil)
    if not groupName or not gangName then
        return nil
    end

    local groupRow = PainelInternal.getOrCreateGroupRow(groupName)
    if not groupRow then
        return nil
    end

    local groupId = tonumber(groupRow.id)
    return {
        src = src,
        groupName = groupName,
        gangName = gangName,
        groupId = groupId,
        groupRow = groupRow,
        canManage = PainelInternal.isLeader(src, groupName, groupId),
    }
end

local function setPlayerGang(targetSrc, gangName, grade)
    local targetPlayer = PainelInternal.getCorePlayer(targetSrc)
    if not targetPlayer or not targetPlayer.Functions or not targetPlayer.Functions.SetGang then
        return false
    end

    local g = tostring(gangName or "none")
    local gr = tonumber(grade) or 0
    local ok = pcall(function()
        targetPlayer.Functions.SetGang(g, gr)
    end)
    if not ok then
        return false
    end

    local refreshed = PainelInternal.getCorePlayer(targetSrc)
    local name = refreshed and refreshed.PlayerData and refreshed.PlayerData.gang and refreshed.PlayerData.gang.name or nil
    if type(name) == "string" then
        return name == g
    end

    return true
end

local function getPlayerGangName(src)
    return PainelInternal.getUserOrganization(src)
end

local function getPlayerGangGrade(src)
    local player = PainelInternal.getCorePlayer(src)
    local gang = player and player.PlayerData and player.PlayerData.gang or nil
    local grade = gang and gang.grade or nil
    if type(grade) == "table" then
        return tonumber(grade.level) or tonumber(grade.grade) or tonumber(grade.id) or 0
    end
    return tonumber(grade) or 0
end

local function getRecruitGrade(gangName)
    if GetResourceState("qbx_core") ~= "started" then
        return 0
    end
    local ok, gangs = pcall(function()
        return exports.qbx_core:GetGangs()
    end)
    if not ok or type(gangs) ~= "table" or type(gangs[gangName]) ~= "table" or type(gangs[gangName].grades) ~= "table" then
        return 0
    end
    local maxGrade = 0
    for gradeId in pairs(gangs[gangName].grades) do
        local n = tonumber(gradeId)
        if n and n > maxGrade then
            maxGrade = n
        end
    end
    return maxGrade
end

local function hirePlayer(src, targetSrc)
    local ctx = getGangContext(src)
    if not ctx then
        PainelInternal.notify(src, _t("permission.title"), _t("farm.noOrganization"), "error")
        return false
    end

    local t = tonumber(targetSrc)
    if not t or t <= 0 then
        return false
    end

    if GetPlayerName(t) == nil then
        PainelInternal.notify(src, _t("permission.title"), _t("permission.playerMustBeOnline"), "error")
        return false
    end

    local targetPlayer = PainelInternal.getCorePlayer(t)
    if not targetPlayer then
        PainelInternal.notify(src, _t("permission.title"), _t("permission.playerMustBeOnline"), "error")
        return false
    end

    if isBanned(ctx.groupId, t) then
        PainelInternal.notify(src, _t("permission.title"), _t("permission.playerBanned"), "error")
        return false
    end

    local currentGang = getPlayerGangName(t)
    if currentGang and currentGang ~= "" then
        if currentGang == ctx.groupName then
            PainelInternal.notify(src, _t("permission.title"), ("O jogador %s já está na organização."):format(tostring(t)), "success")
            return true
        end
    end

    local recruitGrade = getRecruitGrade(ctx.gangName)
    if not setPlayerGang(t, ctx.gangName, recruitGrade) then
        PainelInternal.notify(src, _t("permission.title"), ("Falha ao contratar %s (SetGang)."):format(tostring(t)), "error")
        return false
    end

    PainelInternal.notify(src, _t("permission.title"), string.format(_t("permission.hired"), tostring(t)), "success")
    PainelInternal.notify(t, _t("permission.title"), ("Você foi contratado para %s."):format(ctx.groupName), "success")
    return true
end

local function firePlayer(src, data)
    local ctx = getGangContext(src)
    if not ctx then
        return false
    end

    local target = nil
    if type(data) == "table" then
        target = tonumber(data.passport or data.Passport or data.id)
    else
        target = tonumber(data)
    end

    if not target or target <= 0 then
        return false
    end

    if target == src then
        PainelInternal.notify(src, _t("permission.title"), _t("permission.cantChangeSelf"), "error")
        return false
    end

    if not setPlayerGang(target, "none", 0) then
        return false
    end

    PainelInternal.notify(src, _t("permission.title"), string.format(_t("permission.dismissed"), tostring(target)), "success")
    PainelInternal.notify(target, _t("permission.title"), ("Você foi removido de %s."):format(ctx.groupName), "error")
    return true
end

local function updateGangGrade(src, targetSrc, grade)
    local ctx = getGangContext(src)
    if not ctx then
        return false
    end

    local target = tonumber(targetSrc)
    local gr = tonumber(grade)
    if not target or target <= 0 or gr == nil then
        return false
    end

    if target == src then
        PainelInternal.notify(src, _t("permission.title"), _t("permission.cantChangeSelf"), "error")
        return false
    end

    local actorGrade = getPlayerGangGrade(src)
    local targetGrade = getPlayerGangGrade(target)
    local targetGang = getPlayerGangName(target)

    if targetGang ~= ctx.groupName then
        PainelInternal.notify(src, _t("permission.title"), "O jogador não está na sua organização.", "error")
        return false
    end

    if targetGrade <= actorGrade then
        PainelInternal.notify(src, _t("permission.title"), "Você não pode alterar o cargo de alguém do seu cargo ou superior.", "error")
        return false
    end

    if gr <= actorGrade then
        PainelInternal.notify(src, _t("permission.title"), "Você não pode promover alguém para o seu cargo ou superior.", "error")
        return false
    end

    return setPlayerGang(target, ctx.gangName, gr)
end

local function updateTeamDb(src, targetSrc, teamId)
    local ctx = getGangContext(src)
    if not ctx then
        return false
    end

    if not ctx.canManage then
        PainelInternal.notify(src, _t("permission.title"), _t("permission.noPermission"), "error")
        return false
    end

    local target = tonumber(targetSrc)
    local team = tonumber(teamId)
    if not target or target <= 0 or team == nil then
        return false
    end

    PainelInternal.dbExec(
        "INSERT INTO painel_member_roles (group_id, passport, team_id) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE team_id = VALUES(team_id)",
        { ctx.groupId, target, team }
    )
    return true
end

local function banPlayer(src, data)
    local ctx = getGangContext(src)
    if not ctx then
        return false
    end

    if not ctx.canManage then
        PainelInternal.notify(src, _t("ban.title"), _t("ban.noPermission"), "error")
        return false
    end

    if type(data) ~= "table" then
        return false
    end

    local target = tonumber(data.passport or data.Passport)
    local reason = data.reason or data.Reason
    if not target or target <= 0 then
        return false
    end

    PainelInternal.dbExec(
        "INSERT INTO painel_bans (group_id, passport, reason, banned_by) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE reason = VALUES(reason), banned_by = VALUES(banned_by)",
        { ctx.groupId, target, reason and tostring(reason) or "", src }
    )

    setPlayerGang(target, "none", 0)
    PainelInternal.notify(src, _t("ban.title"), _t("ban.success"), "success")
    return true
end

local function unbanPlayer(src, data)
    local ctx = getGangContext(src)
    if not ctx then
        return false
    end

    if not ctx.canManage then
        PainelInternal.notify(src, _t("ban.title"), _t("ban.noPermissionUnban"), "error")
        return false
    end

    local target = nil
    if type(data) == "table" then
        target = tonumber(data.passport or data.Passport or data.id)
    else
        target = tonumber(data)
    end

    if not target or target <= 0 then
        return false
    end

    PainelInternal.dbExec("DELETE FROM painel_bans WHERE group_id = ? AND passport = ?", { ctx.groupId, target })
    PainelInternal.notify(src, _t("ban.title"), _t("ban.unbanSuccess"), "success")
    return true
end

lib.callback.register("painel:Hire", function(source, targetSrc)
    return hirePlayer(source, targetSrc)
end)

lib.callback.register("painel:Fire", function(source, data)
    return firePlayer(source, data)
end)

lib.callback.register("painel:UpdatePermission", function(source, targetSrc, roleId)
    return updateGangGrade(source, targetSrc, roleId)
end)

lib.callback.register("painel:UpdateTeam", function(source, targetSrc, teamId)
    return updateTeamDb(source, targetSrc, teamId)
end)

lib.callback.register("painel:InsertBanned", function(source, data)
    return banPlayer(source, data)
end)

lib.callback.register("painel:RemoveBanned", function(source, data)
    return unbanPlayer(source, data)
end)
