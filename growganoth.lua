local CFG = {
    withdrawID = 10328,
    withdrawPos = 0,
    withdrawAmount = 200,
    withdrawDelay = 10000,

    dropID1 = 10328,
    dropAmount1 = 1,
    dropDelay1 = 5000,

    dropID2 = 17714,
    dropAmount2 = 1,
    dropDelay2 = 20000,

    consumeID = 13994,
    consumeDelay = 60000,

    tpX = 49,
    tpY = 15,
    tpDelay = 1000,
}

local ALLOWED = {
    "trixie",
}

local PM_COOLDOWN = 2

local running = false
local dropping = false
local lastPm = 0

local function clean(s)
    s = tostring(s or "")
    s = s:gsub("`.", "")
    s = s:gsub("[@%s]", "")
    return s:lower()
end

local function is_allowed(name)
    local n = clean(name)
    for _, a in ipairs(ALLOWED) do
        if clean(a) == n then
            return true
        end
    end
    return false
end

local function teleport(x, y)
    if FindPath then
        FindPath(x, y)
        return
    end
    SendPacketRaw({
        type = 0,
        state = 0,
        int_x = -1,
        int_y = -1,
        pos_x = x * 32,
        pos_y = y * 32
    })
end

local function withdraw()
    SendPacket(2,
        "action|dialog_return\n" ..
        "dialog_name|extra_inventory_player\n" ..
        "buttonClicked|Add It!\n" ..
        "item_id|" .. CFG.withdrawID .. "\n" ..
        "pos|" .. CFG.withdrawPos .. "\n" ..
        "amount_remove|" .. CFG.withdrawAmount
    )
end

local function drop(id, count)
    while dropping do
        Sleep(50)
    end
    dropping = true
    SendPacket(2, "action|drop\n|itemID|" .. id)
    Sleep(150)
    SendPacket(2,
        "action|dialog_return\n" ..
        "dialog_name|drop_item\n" ..
        "itemID|" .. id .. "|\n" ..
        "count|" .. count
    )
    Sleep(150)
    dropping = false
end

local function drop_all()
    log("`9Dropping all items..")

    for _, v in ipairs(GetInventory()) do
        if v.id ~= 18 and v.id ~= 32 then
            local count = GetItemCount(v.id)
            if count > 0 then
                drop(v.id, count)
            end
        end
    end

    log("`9Dropped all items")
end

local function drop_one(id, amount)
    local have = GetItemCount(id)
    if have <= 0 then
        log("`4You don't have item " .. id)
        return
    end
    if not amount or amount <= 0 or amount > have then
        amount = have
    end
    drop(id, amount)
    log("`9Dropped " .. amount .. " of item " .. id)
end

local function consume(id)
    local player = GetLocal()
    SendPacketRaw({
        type = 3,
        int_data = id,
        int_x = math.floor(player.pos_x / 32),
        int_y = math.floor(player.pos_y / 32),
        pos_x = player.pos_x,
        pos_y = player.pos_y,
    })
end

local function show_pos()
    local d =
        "set_default_color|`o\n" ..
        "add_label_with_icon|big|`wIE Position``|left|32|\n" ..
        "add_textbox|`oType the slot position of the item, then press Save.|\n" ..
        "add_spacer|small|\n" ..
        "add_text_input|pos_input|Position:|" .. CFG.withdrawPos .. "|5|\n" ..
        "add_spacer|small|\n" ..
        "add_quick_exit|\n" ..
        "end_dialog|csn_pos|Cancel|Save|\n"

    SendVarlist({ [0] = "OnDialogRequest", [1] = d, netid = -1 })
end

local function start_all()
    RunThread(function()
        while running do
            teleport(CFG.tpX, CFG.tpY)
            Sleep(CFG.tpDelay)
        end
    end)

    RunThread(function()
        while running do
            withdraw()
            Sleep(CFG.withdrawDelay)
        end
    end)

    RunThread(function()
        while running do
            drop(CFG.dropID1, CFG.dropAmount1)
            Sleep(CFG.dropDelay1)
        end
    end)

    RunThread(function()
        while running do
            drop(CFG.dropID2, CFG.dropAmount2)
            Sleep(CFG.dropDelay2)
        end
    end)

    RunThread(function()
        while running do
            consume(CFG.consumeID)
            Sleep(CFG.consumeDelay)
        end
    end)
end

local function handle_pm(sender, text)
    text = text:lower():gsub("^%s+", "")
    if not text:find("^!drop") then return end

    if not is_allowed(sender) then
        log("`6Ignored command from " .. sender)
        return
    end

    local now = os.time()
    if now - lastPm < PM_COOLDOWN then return end
    lastPm = now

    if text:find("^!dropall") then
        RunThread(drop_all)
        return
    end

    local id, amount = text:match("^!drop%s+(%d+)%s*(%d*)")
    if id then
        RunThread(function() drop_one(tonumber(id), tonumber(amount)) end)
    end
end

AddCallback("pm_logs", "OnVarlist", function(varlist)
    if varlist[0] ~= "OnConsoleMessage" then return false end
    if not varlist[1] then return false end

    local msg = varlist[1]:gsub("`.", "")
    local sender, text = msg:match(">>%s*from%s*%((.-)%)%s*in%s*%[.-%]%s*>%s*(.*)$")
    if sender and text then
        sender = sender:gsub("^@", "")
        handle_pm(sender, text)
    end

    return false
end)

AddCallback("hide_dialogs", "OnVarlist", function(varlist)
    if varlist[0] ~= "OnDialogRequest" then return false end

    local dlg = varlist[1]
    if not dlg then return false end

    if running and (dlg:find("extra_inventory_player") or
       dlg:find("add_on_inv_extra") or
       dlg:find("Extra Inventory")) then
        return true
    end

    if (running or dropping) and dlg:find("drop_item") then
        return true
    end

    return false
end)

AddCallback("all_in_one_cmd", "OnPacket", function(type, packet)
    if type ~= 2 then return false end

    if packet:find("dialog_name|csn_pos", 1, true) then
        local v = packet:match("pos_input|(%d+)")
        if v then
            CFG.withdrawPos = tonumber(v)
            log("`2IE position saved: `w" .. CFG.withdrawPos)
        else
            log("`4Please type a number for the position.")
        end
        return true
    end

    if packet:find("action|input\n|text|/pos", 1, true) then
        show_pos()
        return true
    elseif packet:find("action|input\n|text|/stop", 1, true) then
        running = false
        log("`4All-in-one: `wOFF")
        return true
    elseif packet:find("action|input\n|text|/start", 1, true) then
        if not running then
            running = true
            start_all()
            log("`2All-in-one: `wON")
        else
            log("`6Already running.")
        end
        return true
    end

    return false
end)

log("`2/start buat mulai, /stop buat berenti, /pos buat tentuin posisi dko di ie")
