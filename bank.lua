local function tryWasabiAdd(accountId, amount)
    if GetResourceState("wasabi_banking") ~= "started" then
        return false
    end
    pcall(function()
        exports["wasabi_banking"]:AddMoney("society", accountId, amount)
    end)
    return true
end

local function tryWasabiRemove(accountId, amount)
    if GetResourceState("wasabi_banking") ~= "started" then
        return false
    end
    pcall(function()
        exports["wasabi_banking"]:RemoveMoney("society", accountId, amount)
    end)
    return true
end

local function tryRenewedAdd(accountId, amount)
    if GetResourceState("Renewed-Banking") ~= "started" then
        return false
    end
    local ok, res = pcall(function()
        return exports["Renewed-Banking"]:addAccountMoney(accountId, amount)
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

local function trySocietyAdd(accountId, amount)
    if tryRenewedAdd(accountId, amount) then
        return true
    end
    return tryWasabiAdd(accountId, amount)
end

local function trySocietyRemove(accountId, amount)
    if tryRenewedRemove(accountId, amount) then
        return true
    end
    return tryWasabiRemove(accountId, amount)
end

local function getContext(src)
    local groupName = PainelInternal.getUserOrganization(src)
    if not groupName then
        return nil
    end

    local groupRow = PainelInternal.getOrCreateGroupRow(groupName)
    if not groupRow then
        return nil
    end

    local player = PainelInternal.getCorePlayer(src)
    if not player then
        return nil
    end

    return {
        src = src,
        groupName = groupName,
        groupRow = groupRow,
        player = player,
    }
end

local function bankAction(src, amount, actionType)
    local ctx = getContext(src)
    if not ctx then
        return false
    end

    local value = math.floor(tonumber(amount) or 0)
    if value <= 0 then
        return false
    end

    local groupId = tonumber(ctx.groupRow.id)
    if not groupId then
        return false
    end

    local balance = PainelInternal.getGroupBankBalance(groupId)
    local atype = tostring(actionType or "")

    if atype == "deposit" then
        local ok = ctx.player.Functions.RemoveMoney("cash", value, "painel:deposit")
        if not ok then
            PainelInternal.notify(ctx.src, _t("bank.title"), _t("bank.insufficientFunds"), "error")
            return false
        end

        PainelInternal.setGroupBankBalance(groupId, balance + value)
        trySocietyAdd(ctx.groupName, value)
        PainelInternal.notify(ctx.src, _t("bank.title"), _t("bank.depositSuccess"), "success")
        return true
    end

    if atype == "withdraw" then
        if balance < value then
            PainelInternal.notify(ctx.src, _t("bank.title"), _t("bank.insufficientBankFunds"), "error")
            return false
        end

        PainelInternal.setGroupBankBalance(groupId, balance - value)
        trySocietyRemove(ctx.groupName, value)
        ctx.player.Functions.AddMoney("cash", value, "painel:withdraw")
        PainelInternal.notify(ctx.src, _t("bank.title"), _t("bank.withdrawSuccess"), "success")
        return true
    end

    return false
end

lib.callback.register("painel:Bank", function(source, amount, actionType)
    return bankAction(source, amount, actionType)
end)

