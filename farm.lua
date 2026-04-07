Painel = Painel or {}
PainelInternal = PainelInternal or {}

local function ensureSocietyAccount(accountId)
    local ok, balance = pcall(function()
        return exports["wasabi_banking"]:GetAccountBalance(accountId, "society")
    end)
    if ok and balance ~= false then
        return true
    end
    pcall(function()
        exports["wasabi_banking"]:CreateJobAccount(accountId, 0)
    end)
    ok, balance = pcall(function()
        return exports["wasabi_banking"]:GetAccountBalance(accountId, "society")
    end)
    return ok and balance ~= false
end

local function getSocietyBalance(accountId)
    if not ensureSocietyAccount(accountId) then
        return 0
    end
    local ok, balance = pcall(function()
        return exports["wasabi_banking"]:GetAccountBalance(accountId, "society")
    end)
    return ok and tonumber(balance) or 0
end

local function societyRemove(accountId, amount)
    local ok, res = pcall(function()
        return exports["wasabi_banking"]:RemoveMoney("society", accountId, amount)
    end)
    return ok and res == true
end

local function tryRenewedRemove(accountId, amount)
    if GetResourceState("Renewed-Banking") ~= "started" then
        return false
    end
    local ok, res = pcall(function()
        return exports["Renewed-Banking"]:removeAccountMoney(accountId, amount)
    end)
    return ok and res == true
end

local function trySocietyRemove(accountId, amount)
    if tryRenewedRemove(accountId, amount) then
        return true
    end
    if GetResourceState("wasabi_banking") ~= "started" then
        return false
    end
    return societyRemove(accountId, amount)
end

local function getGangContext(src)
    local groupName = PainelInternal.getUserOrganization(src)
    if not groupName then
        return nil
    end

    local groupRow = PainelInternal.getOrCreateGroupRow(groupName)
    if not groupRow then
        return nil
    end

    local groupId = tonumber(groupRow.id)
    local player = PainelInternal.getCorePlayer(src)
    if not player then
        return nil
    end

    return {
        src = src,
        groupName = groupName,
        groupId = groupId,
        groupRow = groupRow,
        player = player,
        canManage = PainelInternal.isLeader(src, groupName, groupId),
    }
end

local function getInventoryCount(src, item)
    if GetResourceState("ox_inventory") == "started" then
        return exports.ox_inventory:Search(src, "count", item) or 0
    end
    return 0
end

local function removeInventoryItem(src, item, amount)
    if GetResourceState("ox_inventory") == "started" then
        return exports.ox_inventory:RemoveItem(src, item, amount) == true
    end
    return false
end

local function updateFarmSettings(src, reward, daily, perFarm)
    local ctx = getGangContext(src)
    if not ctx then
        return false
    end

    if not ctx.canManage then
        PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.noPermission"), "error")
        return false
    end

    local r = math.floor(tonumber(reward) or 0)
    local d = math.floor(tonumber(daily) or 0)
    local p = math.floor(tonumber(perFarm) or 0)
    if r < 0 then
        r = 0
    end
    if d < 0 then
        d = 0
    end
    if p < 0 then
        p = 0
    end

    PainelInternal.dbExec(
        "UPDATE painel_groups SET farm_reward = ?, farm_daily = ?, farm_per_farm = ? WHERE id = ?",
        { r, d, p, ctx.groupId }
    )
    PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.settingsChanged"), "success")
    return true
end

local function deliverFarm(src, data)
    local ctx = getGangContext(src)
    if not ctx then
        return false
    end

    local farmType = nil
    local amount = nil
    if type(data) == "table" then
        farmType = data.farmType or data.type or data.farm or data.name
        amount = tonumber(data.amount or data.Amount or data.count or data.qty or 1)
    end

    farmType = tostring(farmType or "")
    amount = math.floor(tonumber(amount) or 0)
    if farmType == "" or amount <= 0 then
        return false
    end

    local allowedTypes = type(farmGroupConfig) == "table" and farmGroupConfig[ctx.groupName] or nil
    if type(allowedTypes) ~= "table" then
        PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.noItemsConfig"), "error")
        return false
    end

    local isAllowed = false
    for _, t in ipairs(allowedTypes) do
        if t == farmType then
            isAllowed = true
            break
        end
    end

    if not isAllowed then
        PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.noItemsConfig"), "error")
        return false
    end

    local items = type(farmConfig) == "table" and farmConfig[farmType] or nil
    if type(items) ~= "table" or #items == 0 then
        PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.noItemsConfig"), "error")
        return false
    end

    local pricePerFarm = tonumber(ctx.groupRow.farm_price) or 0
    if pricePerFarm <= 0 then
        PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.noPriceConfig"), "error")
        return false
    end

    local totalPayment = pricePerFarm * amount
    local balance = PainelInternal.getGroupBankBalance(ctx.groupId)
    if balance < totalPayment then
        PainelInternal.notify(ctx.src, _t("farm.title"), string.format(_t("farm.insufficientGroupMoney"), amount), "error")
        return false
    end

    for _, itemName in ipairs(items) do
        if getInventoryCount(ctx.src, itemName) < amount then
            PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.missingItems"), "error")
            return false
        end
    end

    for _, itemName in ipairs(items) do
        if not removeInventoryItem(ctx.src, itemName, amount) then
            PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.missingItems"), "error")
            return false
        end
    end

    PainelInternal.setGroupBankBalance(ctx.groupId, balance - totalPayment)
    trySocietyRemove(ctx.groupName, totalPayment)

    ctx.player.Functions.AddMoney("cash", totalPayment, "painel:farm")
    PainelInternal.dbInsert(
        "INSERT INTO painel_farm_deliveries (group_id, passport, farm_type, delivered) VALUES (?, ?, ?, ?)",
        { ctx.groupId, ctx.src, farmType, amount }
    )
    PainelInternal.notify(ctx.src, _t("farm.title"), string.format(_t("farm.delivered"), amount, farmType, totalPayment), "success")
    return true
end

local function rewardFarm(src)
    local ctx = getGangContext(src)
    if not ctx then
        return false
    end

    local today = os.date("%Y-%m-%d")
    local rows = PainelInternal.dbQuery(
        "SELECT 1 FROM painel_farm_goal_rewards WHERE group_id = ? AND passport = ? AND rewarded_on = ? LIMIT 1",
        { ctx.groupId, ctx.src, today }
    )
    if rows and rows[1] then
        PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.alreadyReceivedPayment"), "error")
        return false
    end

    local goal = tonumber(ctx.groupRow.farm_goal) or 0
    local payment = tonumber(ctx.groupRow.farm_goal_payment) or 0
    if goal <= 0 or payment <= 0 then
        return false
    end

    local deliveredRows = PainelInternal.dbQuery(
        "SELECT COALESCE(SUM(delivered), 0) AS total FROM painel_farm_deliveries WHERE group_id = ?",
        { ctx.groupId }
    )
    local totalDelivered = deliveredRows and deliveredRows[1] and tonumber(deliveredRows[1].total) or 0
    if totalDelivered < goal then
        PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.goalNotReached"), "error")
        return false
    end

    ctx.player.Functions.AddMoney("cash", payment, "painel:farm_goal")
    PainelInternal.dbExec(
        "INSERT INTO painel_farm_goal_rewards (group_id, passport, rewarded_on) VALUES (?, ?, ?)",
        { ctx.groupId, ctx.src, today }
    )
    PainelInternal.notify(ctx.src, _t("farm.title"), _t("farm.receivedGoalPayment"), "success")
    return true
end

lib.callback.register("painel:UpdateFarmSettings", function(source, reward, daily, perFarm)
    return updateFarmSettings(source, reward, daily, perFarm)
end)

lib.callback.register("painel:DeliverFarm", function(source, data)
    return deliverFarm(source, data)
end)

lib.callback.register("painel:RewardFarm", function(source)
    return rewardFarm(source)
end)
