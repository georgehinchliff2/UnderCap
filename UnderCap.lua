local AH = C_AuctionHouse
local panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
panel:SetSize(300, 462)
panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -18, -140)
panel:SetFrameStrata("DIALOG")
panel:SetClampedToScreen(true)
panel:SetMovable(true)
panel:EnableMouse(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", panel.StartMoving)
panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
panel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=14})
panel:SetBackdropColor(0.06, 0.07, 0.09, 0.97)
panel:Hide()

local title = CreateFrame("Button", nil, panel)
title:SetPoint("TOPLEFT", 8, -4)
title:SetSize(100, 28)
title:SetNormalFontObject(GameFontNormalLarge)
title:SetHighlightFontObject(GameFontHighlightLarge)
title:SetText("UnderCap")
title:RegisterForDrag("LeftButton")
local dragged = false
title:SetScript("OnMouseDown", function() dragged = false end)
title:SetScript("OnDragStart", function()
    dragged = true
    panel:StartMoving()
end)
title:SetScript("OnDragStop", function() panel:StopMovingOrSizing() end)

local body = CreateFrame("Frame", nil, panel)
body:SetAllPoints(panel)
local collapsed = false
local expandedHeight = 462
local function resizePanel()
    panel:SetHeight(collapsed and 36 or expandedHeight)
end
title:SetScript("OnClick", function()
    if dragged then return end
    collapsed = not collapsed
    body:SetShown(not collapsed)
    resizePanel()
end)

local function label(font, x, y, value)
    local s = body:CreateFontString(nil, "OVERLAY", font)
    s:SetPoint("TOPLEFT", x, y)
    s:SetWidth(270)
    s:SetJustifyH("LEFT")
    s:SetText(value)
    return s
end
label("GameFontNormal", 14, -43, "Max per unit")
local price = CreateFrame("EditBox", nil, body, "InputBoxTemplate")
price:SetPoint("TOPLEFT", 120, -36)
price:SetSize(160, 26)
price:SetAutoFocus(false)
price:SetMaxLetters(24)
price:SetScript("OnEnterPressed", price.ClearFocus)
price:SetScript("OnEscapePressed", price.ClearFocus)
local action = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
action:SetPoint("TOPLEFT", 12, -75)
action:SetSize(276, 26)
local hint = "Select an item in Blizzard's Buy tab. Enter a limit such as 2g 50s or 75c."
local status = label("GameFontHighlightSmall", 14, -112, hint)
local bulk = CreateFrame("CheckButton", nil, body, "UICheckButtonTemplate")
bulk:SetPoint("TOPLEFT", 10, -171)
bulk:SetSize(24, 24)
bulk:SetChecked(true)
bulk.Text:SetText("Bulk commodities (cap on batch average)")
label("GameFontNormalSmall", 14, -205, "Max units per buy (blank = all)")
local units = CreateFrame("EditBox", nil, body, "InputBoxTemplate")
units:SetPoint("TOPLEFT", 205, -196)
units:SetSize(77, 26)
units:SetAutoFocus(false)
units:SetMaxLetters(10)
units:SetText("")
units:SetScript("OnEnterPressed", units.ClearFocus)
units:SetScript("OnEscapePressed", units.ClearFocus)
local counter = label("GameFontNormalSmall", 14, -268, "Select an item to see its purchase average.")
local refresh = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
refresh:SetPoint("TOPRIGHT", -12, -8)
refresh:SetSize(80, 24)
refresh:SetText("Refresh")
label("GameFontNormal", 14, -325, "AH break-even per unit")
local fromInput = label("GameFontHighlightSmall", 14, -348, "")
local fromAverage = label("GameFontHighlightSmall", 14, -403, "")
local function resaleLine(source, cost)
    if not cost then return source.."  --" end
    local tick = AH.SupportsCopperValues() and 1 or 100
    local function gross(netPercent)
        return GetMoneyString(math.ceil(cost * 100 / (netPercent * tick)) * tick)
    end
    return source.."\nFaction (5%)  "..gross(95).."\nNeutral (15%)  "..gross(85)
end
fromInput:SetText(resaleLine("At entered price"))
fromAverage:SetText(resaleLine("At average paid"))
local pendingPurchase
local function logError(operation, item, event, detail)
    local code = detail ~= nil and tostring(detail) or ""
    if event == "AUCTION_HOUSE_SHOW_ERROR" then
        for name,value in pairs(Enum.AuctionHouseError) do
            if value == detail then code = name.." ("..code..")"; break end
        end
    end
    UnderCapErrors = UnderCapErrors or {}
    local count = 1
    for i,entry in ipairs(UnderCapErrors) do
        if entry.operation==operation and entry.item==item and entry.event==event and entry.code==code then
            count = entry.count+1
            table.remove(UnderCapErrors,i)
            break
        end
    end
    table.insert(UnderCapErrors,1,{operation=operation,item=item,event=event,code=code,
        timestamp=GetServerTime(),count=count})
    if #UnderCapErrors>30 then table.remove(UnderCapErrors) end
    return code ~= "" and code or event
end
SLASH_UNDERCAPERRORS1 = "/ucerrors"
SlashCmdList.UNDERCAPERRORS = function()
    if not UnderCapErrors or #UnderCapErrors==0 then print("UnderCap: No recorded auction errors."); return end
    for _,e in ipairs(UnderCapErrors) do
        print(("%s  %s  item %s  %s %s  (x%d)"):format(date("%Y-%m-%d %H:%M:%S",e.timestamp),
            e.operation,tostring(e.item),e.event,e.code,e.count))
    end
end
local visitTotals = {}
local visitCounter
local displayedID
local function purchaseSummary(entry)
    if not entry then return "Bought 0   |   Average —" end
    local average = math.floor(entry.spent / entry.units + 0.5)
    return ("Bought %d   |   Average %s per unit"):format(entry.units, GetMoneyString(average))
end
local function displayAverage(id)
    displayedID = id
    local entry = id and UnderCapPurchaseTotals and UnderCapPurchaseTotals[id]
    fromAverage:SetText(resaleLine("At average paid", entry and entry.spent / entry.units))
    counter:SetText(id and purchaseSummary(entry) or "Select an item to see its purchase average.")
    visitCounter:SetText(id and ("This visit: "..purchaseSummary(visitTotals[id])) or "")
end
local function addPurchase(totals, p)
    local entry = totals[p.id] or {units=0, spent=0}
    entry.units = entry.units + p.units
    entry.spent = entry.spent + p.spent
    totals[p.id] = entry
end
local function recordPurchase(p)
    UnderCapPurchaseTotals = UnderCapPurchaseTotals or {}
    addPurchase(UnderCapPurchaseTotals, p)
    if p.visit == visitTotals then addPurchase(visitTotals, p) end
    if p.commodity then
        UnderCapQuoteHistory = UnderCapQuoteHistory or {}
        table.insert(UnderCapQuoteHistory,1,{time=GetServerTime(),item=p.id,quantity=p.units,
            cap=p.cap,quotedUnit=p.unit,quotedTotal=p.spent})
        if #UnderCapQuoteHistory>30 then table.remove(UnderCapQuoteHistory) end
    end
    if displayedID == p.id then displayAverage(p.id) end
end
local function readQuantity(field, default)
    local input = field:GetText()
    if input == "" then return default end
    local n = input:match("^%d+$") and tonumber(input)
    if n and n > 0 then return n end
end
local function quantityLimit()
    return readQuantity(units, math.huge)
end
local settingsItem
local function saveSetting(name, value)
    if settingsItem then UnderCapItemSettings[settingsItem][name] = value end
end
local queuedPost
local misses = 0
local function clearMisses()
    misses, queuedPost = 0, nil
end
local job
local blocked = {}
local function nativePurchase(j)
    local offer = j.offer
    local message
    if j.commodity then
        local maxTotal = math.min(j.maxTotal,GetMoney())
        message = ("In Blizzard's Buy tab, enter %d and buy only if the final total is at most %s."):format(j.qty, GetMoneyString(maxTotal))
    else
        message = ("In Blizzard's Buy tab, select the listing of %d for %s and click Buyout."):format(offer.quantity, GetMoneyString(offer.buyoutAmount))
    end
    job = nil
    action:SetText("Scan")
    action:Enable()
    status:SetText(message)
end
local function reset(message)
    local cancel = job and (job.state == "quoting" or job.state == "quoted")
    job = nil
    if cancel then AH.CancelCommoditiesPurchase() end
    action:SetText("Scan")
    action:Enable()
    status:SetText(message or hint)
end
reset()
units:SetScript("OnTextChanged",function()
    clearMisses()
    saveSetting("maxUnits", units:GetText())
    if job and job.commodity and job.state ~= "purchase" then reset("Quantity changed. Click Scan.") end
end)
bulk:SetScript("OnClick",function()
    saveSetting("bulk", not not bulk:GetChecked())
    clearMisses()
    if job and job.state ~= "purchase" then reset("Batch setting changed. Click Scan.") end
end)
local function parse(s)
    s = s:lower():match("^%s*(.-)%s*$")
    local value, last = 0, 10001
    while s ~= "" do
        local digits, unit, rest = s:match("^(%d+)%s*([gsc])%s*(.*)$")
        if not digits then return end
        local scale = ({g=10000,s=100,c=1})[unit]
        if scale >= last then return end
        value, last, s = value + tonumber(digits)*scale, scale, rest
    end
    if value > 0 and value <= 100000000000 then return value end
end
local sellLabel = label("GameFontNormal", 14, -468, "List per unit")
local sellPrice = CreateFrame("EditBox", nil, body, "InputBoxTemplate")
sellPrice:SetPoint("TOPLEFT", 110, -460)
sellPrice:SetSize(102, 26)
sellPrice:SetAutoFocus(false)
sellPrice:SetMaxLetters(24)
sellPrice:SetScript("OnEnterPressed", sellPrice.ClearFocus)
sellPrice:SetScript("OnEscapePressed", sellPrice.ClearFocus)
local post = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
post:SetPoint("TOPLEFT", 222, -461)
post:SetSize(65, 25)
post:SetText("Post")
local sellHint = label("GameFontHighlightSmall", 14, -527, "")
label("GameFontNormalSmall", 14, -237, "Min units per buy (blank = 1)")
local minUnits = CreateFrame("EditBox", nil, body, "InputBoxTemplate")
minUnits:SetPoint("TOPLEFT", 205, -228)
minUnits:SetSize(77, 26)
minUnits:SetAutoFocus(false)
minUnits:SetMaxLetters(10)
minUnits:SetText("")
visitCounter = label("GameFontNormalSmall", 14, -290, "")
minUnits:SetScript("OnEnterPressed", minUnits.ClearFocus)
minUnits:SetScript("OnEscapePressed", minUnits.ClearFocus)
local function minimumQuantity()
    return readQuantity(minUnits, 1)
end
minUnits:SetScript("OnTextChanged", function()
    clearMisses()
    saveSetting("minUnits", minUnits:GetText())
    if job and job.state ~= "purchase" then reset("Minimum changed. Click Scan.") end
end)
local missLabel = label("GameFontNormalSmall", 14, -500, "Post 1 after missed scans")
local missField = CreateFrame("EditBox", nil, body, "InputBoxTemplate")
missField:SetPoint("TOPLEFT", 205, -491)
missField:SetSize(77, 26)
missField:SetAutoFocus(false)
missField:SetMaxLetters(6)
missField:SetText("")
missField:SetScript("OnEnterPressed", missField.ClearFocus)
missField:SetScript("OnEscapePressed", missField.ClearFocus)
missField:SetScript("OnTextChanged", function()
    clearMisses()
    saveSetting("postAfter", missField:GetText())
end)
local sellShown, sellGUID, posting
local function sellSelection()
    local f = AuctionHouseFrame
    if not f or not f:IsShown() then return end
    local sell = f.CommoditiesSellFrame
    if not sell or not sell:IsShown() then sell = f.ItemSellFrame end
    if not sell or not sell:IsShown() then return end
    local loc = sell:GetItem()
    if loc and loc:IsValid() then return sell, loc end
    return sell
end
local function selected()
    local f = AuctionHouseFrame
    if not f or not f:IsShown() or f.BuyDialog:IsShown() then return end
    if f.CommoditiesBuyFrame:IsShown() then
        local id = f.CommoditiesBuyFrame:GetItemID()
        if id then return AH.MakeItemKey(id), true end
    elseif f.ItemBuyFrame:IsShown() then
        return f.ItemBuyFrame.itemKey, false
    end
end
local function same(a,b)
    return a and b and a.itemID == b.itemID and a.itemLevel == b.itemLevel and
        a.itemSuffix == b.itemSuffix and a.battlePetSpeciesID == b.battlePetSpeciesID
end
local function selectSettings(id)
    if id == settingsItem then return end
    settingsItem = nil
    UnderCapItemSettings = UnderCapItemSettings or {}
    local values = id and UnderCapItemSettings[id]
    if not values then
        values = {maxUnits=UnderCapMaxUnits or "", minUnits=UnderCapMinUnits or "",
            postAfter=UnderCapPostAfterMisses or ""}
        if id then UnderCapItemSettings[id] = values end
    end
    price:SetText(values.price or "")
    sellPrice:SetText(values.sellPrice or "")
    units:SetText(values.maxUnits or "")
    minUnits:SetText(values.minUnits or "")
    missField:SetText(values.postAfter or "")
    bulk:SetChecked(values.bulk ~= false)
    clearMisses()
    settingsItem = id
end
local buyPostKey, pendingWarning
local function updateSell(sell, loc, key)
    if sell then key = nil end
    local sellID = loc and C_Item.GetItemID(loc)
    selectSettings(key and key.itemID or sellID)
    local visible = sell ~= nil or key ~= nil
    missLabel:SetShown(key ~= nil)
    missField:SetShown(key ~= nil)
    if sellShown ~= visible then
        sellShown = visible
        for _,control in ipairs({sellLabel,sellPrice,post,sellHint}) do control:SetShown(visible) end
        expandedHeight = visible and 570 or 462
        resizePanel()
    end
    local changed = (key or buyPostKey) and not same(key,buyPostKey)
    buyPostKey = key
    if changed then
        clearMisses()
        pendingWarning = nil
        post:SetText(key and "Post 1" or "Post")
        sellHint:SetText(key and "List one matching bag item for the shortest duration." or "")
    end
    if key then sellGUID = nil; return end
    local guid = loc and C_Item.GetItemGUID(loc)
    if guid ~= sellGUID or (visible and not guid and not posting and sellHint:GetText()=="") then
        sellGUID = guid
        if not posting then sellHint:SetText(guid and "Set quantity and duration in the Sell tab." or "Select an item from your bags in the Sell tab.") end
    end
    return sellID
end
local function postFromBags(key, commodity, amount, automatic)
    if not same(key,buyPostKey) then return sellHint:SetText("Selection changed. Enter the price again.") end
    if not AH.IsThrottledMessageSystemReady() then return sellHint:SetText("Auction house is busy. Click Post 1 again shortly.") end
    local found, link
    for bag=0,(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS) do
        for slot=1,C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag,slot)
            if info and not info.isLocked and info.itemID == key.itemID then
                local location = ItemLocation:CreateFromBagAndSlot(bag,slot)
                if AH.IsSellItemValid(location,false) and (commodity or same(AH.GetItemKeyFromItem(location),key)) then
                    if not commodity and (not info.hyperlink or (found and link ~= info.hyperlink)) then
                        return sellHint:SetText("Different copies match. Choose the exact one in the Sell tab.")
                    end
                    found,link = found or location,info.hyperlink
                end
            end
        end
    end
    if not found then return sellHint:SetText("You need one matching, auctionable item in your bags.") end
    local deposit
    if commodity then deposit = AH.CalculateCommodityDeposit(key.itemID,1,1)
    else deposit = AH.CalculateItemDeposit(found,1,1) end
    if not deposit or GetMoney() < deposit then return sellHint:SetText("Insufficient funds or deposit unavailable.") end
    local guid = C_Item.GetItemGUID(found)
    local confirm = pendingWarning and pendingWarning.guid == guid and pendingWarning.amount == amount
    pendingWarning = nil
    posting = {automatic=automatic, key=key, commodity=commodity, amount=amount, deadline=GetTime()+20,id=key.itemID,operation=commodity and "commodity post" or "item post"}
    local needsConfirm
    if commodity then
        if confirm then AH.ConfirmPostCommodity(found,1,1,amount)
        else needsConfirm = AH.PostCommodity(found,1,1,amount) end
    elseif confirm then AH.ConfirmPostItem(found,1,1,nil,amount)
    else needsConfirm = AH.PostItem(found,1,1,nil,amount) end
    if needsConfirm and posting then
        posting = nil
        pendingWarning = {guid=guid,amount=amount}
        post:SetText("Confirm")
        sellHint:SetText("WoW flagged this price. Click Confirm to list one at "..GetMoneyString(amount)..".")
    elseif posting then
        post:SetText("Post 1")
        sellHint:SetText("Submitting one listing...")
    end
end
sellPrice:SetScript("OnTextChanged",function()
    saveSetting("sellPrice", sellPrice:GetText())
    clearMisses()
    pendingWarning = nil
    if buyPostKey then post:SetText("Post 1") end
end)
post:SetScript("OnClick",function()
    clearMisses()
    if posting then return end
    if pendingPurchase or (job and job.state=="quoting") then return sellHint:SetText("Wait for the current buy request to finish.") end
    local sell,loc = sellSelection()
    local key,commodity = selected()
    if not sell and key then
        selectSettings(key.itemID)
        local amount = parse(sellPrice:GetText())
        if not amount or (not AH.SupportsCopperValues() and amount%100 ~= 0) then
            return sellHint:SetText("Enter a valid listing price, such as 2g 50s.")
        end
        return postFromBags(key,commodity,amount)
    end
    if not loc or not sellGUID or C_Item.GetItemGUID(loc) ~= sellGUID then
        updateSell(sell,loc)
        return sellHint:SetText("Select the bag item and enter its listing price.")
    end
    local amount = parse(sellPrice:GetText())
    if not amount or (not AH.SupportsCopperValues() and amount % 100 ~= 0) then
        return sellHint:SetText("Enter a positive listing price, such as 2g 50s, in supported denominations.")
    end
    if sell.pendingPost or sell.multisellInProgress then return sellHint:SetText("Finish the pending post in the Sell tab.") end
    if sell == AuctionHouseFrame.ItemSellFrame then sell.SecondaryPriceInput:SetAmount(0) end
    sell.PriceInput:SetAmount(amount)
    if sell.PriceInput:GetAmount() ~= amount then return sellHint:SetText("This price exceeds the Sell tab's limits.") end
    local ok, reason = sell:CanPostItem()
    if not ok then return sellHint:SetText(reason or "Check the quantity, duration and deposit in the Sell tab.") end
    posting = {deadline=GetTime()+20,id=C_Item.GetItemID(loc),operation="Sell tab post"}
    sell:PostItem()
    if posting then sellHint:SetText("Posting... Complete any prompt in the Sell tab.") end
end)
local function showWaiting(state, message)
    action:Disable()
    local caption = state == "quoting" and "Checking price..." or "Scanning..."
    action:SetText(state == "purchase" and "Buying..." or caption)
    status:SetText(message)
end
local function waiting(state, message)
    job.state, job.deadline = state, GetTime()+20
    showWaiting(state, message)
end
-- Keep the clicked control enabled until the client receives the request.
-- The API can dispatch its result synchronously, before it returns.
local function submit(j, state, message, api, ...)
    j.state, j.deadline = state, GetTime()+20
    api(...)
    if job == j and j.state == state then showWaiting(state, message) end
end
local function ready(state, qty, amount, message)
    local gold = math.floor(amount / 10000)
    local silver = math.floor(amount / 100) % 100
    action:SetText(("Buy %d for %dg %ds %dc"):format(qty, gold, silver, amount % 100))
    action:Enable()
    job.state, job.deadline = state, nil
    status:SetText(message)
end
local ownQuoteRequest
local function invalidateExternalQuote()
    if job and (job.state=="quoted" or job.state=="quoting") then
        -- The active quote belongs to the other caller. Do not cancel theirs.
        job=nil
        reset("The active auction quote changed. Request a new quote.")
    end
end
hooksecurefunc(AH,"StartCommoditiesPurchase",function(id,qty)
    if not ownQuoteRequest or ownQuoteRequest~=job or id~=job.key.itemID or qty~=job.qty then
        invalidateExternalQuote()
    end
end)
hooksecurefunc(AH,"CancelCommoditiesPurchase",invalidateExternalQuote)
hooksecurefunc(AH,"ConfirmCommoditiesPurchase",invalidateExternalQuote)
local function matchesStack(unit,total,qty)
    if type(unit)~="number" or type(total)~="number" or unit<=0 or total<=0 or total%1~=0 then return false end
    local tick=AH.SupportsCopperValues() and 1 or 100
    -- Forever can report a rounded-down average when a stack spans prices.
    -- Only adjacent rounding ticks qualify; the exact total is checked separately.
    local ticks = total/qty/tick
    return unit==math.floor(ticks)*tick or unit==math.ceil(ticks)*tick
end
local function requestQuote()
    if posting or pendingPurchase then
        action:SetText("Get price for "..job.qty)
        action:Enable()
        status:SetText("Wait for the current transaction, then click Get price.")
        return
    end
    if not AH.IsThrottledMessageSystemReady() then
        action:SetText("Get price for "..job.qty)
        action:Enable()
        status:SetText("Auction house is busy. Click Get price again shortly.")
        return
    end
    job.operation = "commodity quote"
    ownQuoteRequest=job
    submit(job, "quoting", "Waiting for the live price...", AH.StartCommoditiesPurchase,
        job.key.itemID, job.qty, job.unitPrice)
    ownQuoteRequest=nil
end
local function missedScan(j, message)
    reset(message)
    local threshold = readQuantity(missField)
    if not threshold or not same(selected(),j.key) or not same(buyPostKey,j.key)
        or posting or pendingPurchase or pendingWarning then return end
    local amount = parse(sellPrice:GetText())
    if not amount or (not AH.SupportsCopperValues() and amount%100 ~= 0) then
        sellHint:SetText("Enter a valid List per unit price to enable posting after misses.")
        return
    end
    misses = misses + 1
    if misses < threshold then
        status:SetText(("%s (%d/%d misses)"):format(message, misses, threshold))
        sellHint:SetText(("%d/%d misses toward posting one at %s."):format(misses,threshold,GetMoneyString(amount)))
        return
    end
    clearMisses()
    status:SetText("Miss threshold reached.")
    if blocked["automatic post"] then
        queuedPost = {key=j.key, commodity=j.commodity, amount=amount, click=true}
        action:SetText("Post 1")
        sellHint:SetText("Click Post 1 to list one at "..GetMoneyString(amount)..".")
        return
    end
    if not AH.IsThrottledMessageSystemReady() then
        queuedPost = {key=j.key, commodity=j.commodity, amount=amount}
        sellHint:SetText("Waiting for the auction house to list one.")
        return
    end
    postFromBags(j.key,j.commodity,amount,true)
end
local function inspect(fromScanClick)
    local j = job
    local id = j.key.itemID
    local full
    if j.commodity then full = AH.HasFullCommoditySearchResults(id)
    else full = AH.HasFullItemSearchResults(j.key) end
    if j.commodity and not full then
        j.state = "page"
        return
    end
    local cash = GetMoney()
    local count, best = 0, nil
    if j.commodity then
        local tiers = {}
        for i=1,AH.GetNumCommoditySearchResults(id) do
            local r = AH.GetCommoditySearchResultInfo(id,i)
            if r and r.unitPrice > 0 and r.unitPrice < j.cap and
                (not r.containsAccountItem or r.containsOwnerItem) then
                local n = r.quantity - (r.numOwnerItems or 0)
                if n > 0 then
                    table.insert(tiers,{p=r.unitPrice,n=n})
                    count = count+n
                end
            end
        end
        table.sort(tiers,function(a,b) return a.p < b.p end)
        -- A quote supplies a total, not its individual price tiers. Even if
        -- listings change, each other unit must cost at least one price tick.
        local tick = AH.SupportsCopperValues() and 1 or 100
        local excess, qty = 0, 0
        for _,t in ipairs(tiers) do
            local n = math.min(t.n, math.floor(cash/t.p), j.limit-qty)
            if not j.bulk and t.p > tick then
                n = math.min(n, math.floor((j.cap-1-tick-excess)/(t.p-tick)))
            end
            if n <= 0 then break end
            qty, cash, excess = qty+n, cash-n*t.p, excess+n*(t.p-tick)
            if n < t.n then break end
        end
        if qty >= j.minimum then
            j.qty = qty
            local total = excess + qty*tick
            -- Integer copper totals allow a fractional average per unit.
            -- Subtract one copper from the batch ceiling to exclude equality.
            j.maxTotal = j.bulk and (j.cap*qty - 1) or (j.cap - 1 + (qty-1)*tick)
            j.limitName = j.bulk and "batch limit" or "strict batch limit"
            if blocked["commodity quote"] or blocked["commodity purchase"] then return nativePurchase(j) end
            j.unitPrice = math.ceil(total / qty / tick)*tick
            j.state, j.deadline = "quoteReady", nil
            if fromScanClick then return requestQuote() end
            action:SetText("Get price for "..qty)
            action:Enable()
            status:SetText("Eligible units found. Click for a live price.")
            return
        end
    else
        for i=1,AH.GetNumItemSearchResults(j.key) do
            local r = AH.GetItemSearchResultInfo(j.key,i)
            if r and same(j.key,r.itemKey) and not r.containsOwnerItem and not r.containsAccountItem
                and not j.done[r.auctionID] and r.buyoutAmount and r.buyoutAmount > 0
                and r.quantity >= j.minimum and r.buyoutAmount/r.quantity < j.cap then
                count = count+1
                if r.buyoutAmount <= cash and (not best or
                    r.buyoutAmount/r.quantity < best.buyoutAmount/best.quantity) then best = r end
            end
        end
        if best then
            clearMisses()
            j.offer = best
            if blocked["item buyout"] then return nativePurchase(j) end
            ready("ready", best.quantity, best.buyoutAmount,
                count.." eligible auctions. Button shows the full listing price.")
            return
        end
    end
    if not full then
        j.state = "page"
        return
    end
    if not fromScanClick then
        local message = count > 0 and "Matching listings exceed your available gold." or "No more listings below your limit."
        if j.minimum > 1 then message = ("No eligible purchase of at least %d units."):format(j.minimum) end
        if j.freshSearch then missedScan(j,message) else reset(message) end
    end
end
local nextSearch = 0
local staleQuoteItem
local function search()
    job.operation = "auction search"
    if GetTime()<nextSearch or not AH.IsThrottledMessageSystemReady() then
        waiting("searchQueued","Refresh queued. Waiting for the auction house...")
        return
    end
    job.freshSearch = true
    nextSearch=GetTime()+1
    waiting("search","Scanning the selected item...")
    AH.SendSearchQuery(job.key,{},false)
end
local function startScan(forceRefresh)
    if queuedPost then return status:SetText("Waiting to list one item.") end
    local key,commodity = selected()
    if key then selectSettings(key.itemID) end
    local cap = parse(price:GetText())
    if not key then return reset("Open an item's listings in Blizzard's Buy tab first.") end
    if not cap then return reset("Include the currency, for example 1g 25s or 40c.") end
    if missField:GetText() ~= "" and not readQuantity(missField) then
        return reset("Enter a positive whole number of missed scans, or leave it blank.")
    end
    local limit = quantityLimit()
    local minimum = minimumQuantity()
    if not minimum then return reset("Min units must be a positive whole number, or blank for 1.") end
    if commodity and limit and minimum > limit then return reset("Min units cannot exceed max units per buy.") end
    if commodity and not limit then return reset("Enter a positive whole number of units, or leave it blank for all.") end
    forceRefresh = forceRefresh or staleQuoteItem==key.itemID
    job = {key=key, commodity=commodity, cap=cap, bulk=bulk:GetChecked(), limit=limit, minimum=minimum, done={}}
    if commodity and job.bulk and limit~=math.huge then
        job.direct,job.state,job.qty,job.unitPrice=true,"quoteReady",limit,cap
        job.maxTotal=cap*limit-1
        job.limitName="stack limit"
        if blocked["commodity quote"] or blocked["commodity purchase"] then return nativePurchase(job) end
        return requestQuote()
    end
    -- The Buy tab usually already holds the full commodity list. Inspect it
    -- on this click so the restricted quote request has a hardware event.
    if blocked["auction search"] then
        if forceRefresh then return reset("Refresh this item in Blizzard's Buy tab. WoW blocked UnderCap's search.") end
        if AH.HasSearchResults(key) then inspect() else reset("Refresh the item in Blizzard's Buy tab, then click Scan.") end
        return
    end
    if not forceRefresh and AH.HasSearchResults(key) and ((commodity and AH.HasFullCommoditySearchResults(key.itemID))
        or (not commodity and AH.GetNumItemSearchResults(key) > 0)) then
        inspect(true)
        if job and job.state == "page" then waiting("page","Loading more auction results...") end
        if not job or job.state then return end
    end
    search()
end
refresh:SetScript("OnClick",function()
    if job and (job.state=="purchase" or job.state=="searchQueued" or job.state=="search"
        or job.state=="page" or job.state=="refresh") then return end
    if job and job.state=="quoteReady" then clearMisses() end
    reset()
    startScan(true)
end)
action:SetScript("OnClick",function()
    local j = job
    if queuedPost and queuedPost.click then
        local request = queuedPost
        if not same(selected(),request.key) or parse(sellPrice:GetText()) ~= request.amount then
            clearMisses()
            return reset("Selection or listing price changed. Scan again.")
        end
        if posting or pendingPurchase or not AH.IsThrottledMessageSystemReady() then
            return status:SetText("Auction house is busy. Click Post 1 again shortly.")
        end
        clearMisses()
        return postFromBags(request.key,request.commodity,request.amount)
    end
    if not j then return startScan() end
    if not same(selected(),j.key) or parse(price:GetText()) ~= j.cap or minimumQuantity() ~= j.minimum then return reset() end
    if posting or pendingPurchase then return status:SetText("Wait for the current transaction to finish.") end
    if j.state == "quoteReady" then
        requestQuote()
    elseif j.state == "quoted" then
        if not matchesStack(j.quotedUnit,j.total,j.qty) or j.quotedUnit>j.cap or j.total>j.maxTotal
            or j.total/j.qty>=j.cap or quantityLimit()~=j.limit
            or (not not bulk:GetChecked())~=(not not j.bulk) then
            return reset("Quote or settings changed. Request a new quote.")
        end
        if AH.GetQuoteDurationRemaining() <= 0 then return reset("Quote expired. Scan again.") end
        if GetMoney() < j.total then return reset("Insufficient gold for "..GetMoneyString(j.total)..".") end
        j.operation = "commodity purchase"
        pendingPurchase = {visit=visitTotals, id=j.key.itemID, units=j.qty, spent=j.total, commodity=true,
            cap=j.cap,unit=j.quotedUnit,deadline=GetTime()+20}
        submit(j, "purchase", "Submitting the purchase...", AH.ConfirmCommoditiesPurchase, j.key.itemID, j.qty)
    elseif j.state == "ready" then
        local offer = j.offer
        for i=1,AH.GetNumItemSearchResults(j.key) do
            local r = AH.GetItemSearchResultInfo(j.key,i)
            if r and r.auctionID == offer.auctionID and r.buyoutAmount == offer.buyoutAmount
                and r.quantity == offer.quantity and same(r.itemKey,j.key) and not r.containsOwnerItem
                and not r.containsAccountItem and r.buyoutAmount <= GetMoney() then
                j.operation = "item buyout"
                pendingPurchase = {visit=visitTotals, id=j.key.itemID, units=r.quantity, spent=r.buyoutAmount, auction=r.auctionID,deadline=GetTime()+20}
                submit(j, "purchase", "Submitting the displayed buyout...", AH.PlaceBid, r.auctionID, r.buyoutAmount)
                return
            end
        end
        waiting("refresh","That listing sold or changed. Looking for the next match...")
    end
end)
price:SetScript("OnTextChanged",function()
    saveSetting("price", price:GetText())
    clearMisses()
    fromInput:SetText(resaleLine("At entered price", parse(price:GetText())))
    if job and job.state ~= "purchase" then reset() end
end)
panel:SetScript("OnUpdate",function()
    local key,commodity = selected()
    local id = key and key.itemID
    local sell,loc = sellSelection()
    local sellID = updateSell(sell,loc,key)
    local j = job
    if queuedPost and not queuedPost.click and same(key,queuedPost.key) and not j and not posting and not pendingPurchase
        and AH.IsThrottledMessageSystemReady() then
        local request = queuedPost
        queuedPost = nil
        if parse(sellPrice:GetText()) == request.amount then
            postFromBags(key,request.commodity,request.amount,true)
        end
    end
    id = id or sellID
    if posting and GetTime() > posting.deadline then
        logError(posting.operation,posting.id,"TIMEOUT")
        posting = nil
        sellHint:SetText("Post unconfirmed. Check your auctions before retrying.")
    end
    if pendingPurchase and GetTime()>pendingPurchase.deadline then
        logError(pendingPurchase.commodity and "commodity purchase" or "item buyout",pendingPurchase.id,"TIMEOUT")
        pendingPurchase=nil
    end
    if id ~= displayedID then displayAverage(id) end
    if not j then
        local limit=commodity and bulk:GetChecked() and quantityLimit()
        local caption=limit and limit~=math.huge and ("Get quote for "..limit) or "Scan"
        if queuedPost and queuedPost.click then caption="Post 1" end
        if action:GetText()~=caption then action:SetText(caption) end
        return
    end
    if j.failureUntil and GetTime() >= j.failureUntil then
        pendingPurchase = nil
        return reset("Commodity purchase failed. See /ucerrors.")
    end
    if not same(key,j.key) then return reset("Selection changed. Scan again.") end
    if j.deadline and GetTime() > j.deadline then
        if j.state~="purchase" then logError(j.operation or j.state,j.key.itemID,"TIMEOUT") end
        return reset("Request timed out. Check your purchases before rescanning.")
    end
    if j.state == "quoted" and AH.GetQuoteDurationRemaining() <= 0 then return reset("Quote expired. Scan again.") end
    if (j.state=="refresh" or j.state=="searchQueued") and GetTime()>=nextSearch and AH.IsThrottledMessageSystemReady() then search()
    elseif j.state == "page" and AH.IsThrottledMessageSystemReady() then
        if blocked["loading more listings"] then return reset("Scroll through the listings in Blizzard's Buy tab, then click Scan.") end
        j.operation = "loading more listings"
        j.state = "search"
        status:SetText("Loading more auction results...")
        local full
        if j.commodity then full = AH.RequestMoreCommoditySearchResults(j.key.itemID)
        else full = AH.RequestMoreItemSearchResults(j.key) end
        if full then inspect() end
    end
end)
local events = {"ADDON_LOADED","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","ITEM_SEARCH_RESULTS_ADDED",
    "AUCTION_HOUSE_AUCTION_CREATED","AUCTION_HOUSE_POST_ERROR",
    "ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN",
    "AUCTION_HOUSE_NEW_RESULTS_RECEIVED","COMMODITY_SEARCH_RESULTS_RECEIVED",
    "ITEM_SEARCH_RESULTS_UPDATED","COMMODITY_SEARCH_RESULTS_ADDED","COMMODITY_SEARCH_RESULTS_UPDATED",
    "COMMODITY_PRICE_UNAVAILABLE","COMMODITY_PRICE_UPDATED","COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASE_FAILED","AUCTION_HOUSE_PURCHASE_COMPLETED","AUCTION_HOUSE_SHOW_ERROR"}
for _,event in ipairs(events) do panel:RegisterEvent(event) end
panel:SetScript("OnEvent",function(_,event,arg,total)
    if event=="AUCTION_HOUSE_SHOW_ERROR" and arg~=nil and arg==Enum.AuctionHouseError.IsBusy then
        nextSearch=math.max(nextSearch,GetTime()+3)
    end
    if posting then
        if event == "AUCTION_HOUSE_AUCTION_CREATED" then
            posting = nil
            post:SetText(buyPostKey and "Post 1" or "Post")
            sellHint:SetText("Auction listed.")
        elseif event == "AUCTION_HOUSE_POST_ERROR" or event == "AUCTION_HOUSE_SHOW_ERROR" or
            ((event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN") and arg == "UnderCap") then
            local manual = posting.automatic and (event=="ADDON_ACTION_BLOCKED" or event=="ADDON_ACTION_FORBIDDEN")
            if manual then
                blocked["automatic post"] = true
                if same(selected(),posting.key) and parse(sellPrice:GetText()) == posting.amount then
                    queuedPost = {key=posting.key, commodity=posting.commodity, amount=posting.amount, click=true}
                    action:SetText("Post 1")
                end
            end
            local reason=logError(posting.operation,posting.id,event,event=="AUCTION_HOUSE_SHOW_ERROR" and arg or total)
            posting = nil
            sellHint:SetText(manual and "WoW requires a click. Click Post 1 to list one." or ("Post unsuccessful: "..reason..". See /ucerrors."))
            return
        end
    end
    local p = pendingPurchase
    local failure
    if p then
        -- Some responses send the generic failure before the specific AH
        -- error. Keep its transaction context briefly for either ordering.
        if p.commodity and event=="COMMODITY_PURCHASE_FAILED" and job and job.state=="purchase" then
            logError("commodity purchase",p.id,event)
            job.failureUntil = job.failureUntil or GetTime()+1
            return
        end
        if (p.commodity and event == "COMMODITY_PURCHASE_SUCCEEDED") or
            (p.auction and event == "AUCTION_HOUSE_PURCHASE_COMPLETED" and arg == p.auction) then
            pendingPurchase = nil
            recordPurchase(p)
        elseif event == "AUCTION_HOUSE_SHOW_ERROR" or (p.commodity and event == "COMMODITY_PURCHASE_FAILED")
            or ((event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN") and arg == "UnderCap") then
            failure=logError(p.commodity and "commodity purchase" or "item buyout",p.id,event,
                event=="AUCTION_HOUSE_SHOW_ERROR" and arg or total)
            pendingPurchase = nil
            if not job or job.state~="purchase" then return end
            job.failureUntil = nil
            if event=="AUCTION_HOUSE_SHOW_ERROR" and (arg==Enum.AuctionHouseError.ItemNotFound or
                arg==Enum.AuctionHouseError.ItemNotAvailable) then
                if not same(selected(),job.key) or parse(price:GetText())~=job.cap
                    or minimumQuantity() ~= job.minimum
                    or (job.commodity and (quantityLimit()~=job.limit or (not not bulk:GetChecked())~=(not not job.bulk))) then
                    return reset("Listing unavailable. Scan with your current settings.")
                end
                if p.auction then job.done[p.auction]=true end
                if job.direct then return reset("Stack unavailable. Request a fresh quote.") end
                waiting("refresh","Listing unavailable. Looking for the next match...")
                return
            end
        end
    end
    if event == "ADDON_LOADED" and arg == "UnderCap" then
        UnderCapItemSettings = UnderCapItemSettings or {}
        panel:UnregisterEvent("ADDON_LOADED")
        return
    end
    if event == "AUCTION_HOUSE_SHOW" then
        clearMisses()
        visitTotals = {}
        local key = selected()
        local sell,loc = sellSelection()
        updateSell(sell,loc,key)
        displayAverage(key and key.itemID)
        reset()
        panel:Show()
        return
    end
    if event == "AUCTION_HOUSE_CLOSED" then
        selectSettings(nil)
        posting, sellGUID, buyPostKey, pendingWarning = nil,nil,nil,nil
        post:SetText("Post")
        if pendingPurchase and pendingPurchase.commodity then pendingPurchase = nil end
        reset()
        panel:Hide()
        return
    end
    local j = job
    if not j then return end
    if (event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN") and arg == "UnderCap" then
        local operation = j.operation
        if not failure then logError(operation or j.state,j.key.itemID,event,total) end
        if operation then blocked[operation] = true end
        if (operation == "commodity quote" or operation == "commodity purchase") and j.qty then return nativePurchase(j) end
        if operation == "item buyout" and j.offer then return nativePurchase(j) end
        return reset("WoW restricted "..(operation or "the current action")..". Refresh the listings in Blizzard's Buy tab, then click Scan.")
    end
    if j.state == "quoting" and (event == "COMMODITY_PRICE_UNAVAILABLE" or
        (event == "AUCTION_HOUSE_SHOW_ERROR" and (arg == Enum.AuctionHouseError.ItemNotFound or arg == Enum.AuctionHouseError.ItemNotAvailable))) then
        staleQuoteItem = j.key.itemID
        return missedScan(j, "No live quote available for this stack.")
    end
    if event == "AUCTION_HOUSE_SHOW_ERROR" and (failure or j.state=="search" or j.state=="quoting" or j.state=="page")
        or event=="COMMODITY_PURCHASE_FAILED" and failure
        or event=="COMMODITY_PRICE_UNAVAILABLE" and (j.state=="quoting" or j.state=="quoted") then
        local reason=failure or logError(j.operation or j.state,j.key.itemID,event,arg)
        return reset("Auction request failed: "..reason..". See /ucerrors.")
    end
    if j.state == "purchase" then
        if (j.commodity and event == "COMMODITY_PURCHASE_SUCCEEDED") or
            (not j.commodity and event == "AUCTION_HOUSE_PURCHASE_COMPLETED" and arg == j.offer.auctionID) then
            if not j.commodity then j.done[arg] = true end
            if parse(price:GetText()) ~= j.cap then return reset("Purchased. Scan with your new limit.") end
            if minimumQuantity() ~= j.minimum then return reset("Purchased. Scan with your new minimum.") end
            if j.commodity and quantityLimit() ~= j.limit then return reset("Purchased. Scan with your new quantity.") end
            if j.commodity and (not not bulk:GetChecked()) ~= (not not j.bulk) then return reset("Purchased. Scan with your new batch setting.") end
            if j.direct then return reset("Purchased. Request a quote for the next stack.") end
            waiting("refresh","Purchased. Refreshing remaining listings...")
        end
    elseif event == "COMMODITY_PRICE_UPDATED" and (j.state == "quoting" or j.state == "quoted") then
        if type(total)~="number" or total<=0 then return reset("No valid live quote was returned. Scan again.") end
        if total>j.maxTotal then
            local message
            if j.direct then
                message = ("Quote for %d: %s. Must be below %s."):format(j.qty,GetMoneyString(total),GetMoneyString(j.cap*j.qty))
            else
                staleQuoteItem=j.key.itemID
                message = ("Quote for %d: %s. Your %s was %s. Scan for fresh prices."):format(
                    j.qty,GetMoneyString(total),j.limitName,GetMoneyString(j.maxTotal))
            end
            if j.state=="quoting" and matchesStack(arg,total,j.qty) then return missedScan(j,message) end
            return reset(message)
        end
        if total>GetMoney() then return reset("Insufficient gold for the live total of "..GetMoneyString(total)..".") end
        if not matchesStack(arg,total,j.qty) or arg>j.cap or total/j.qty>=j.cap then
            logError(j.operation,j.key.itemID,"QUOTE_MISMATCH",("qty=%s unit=%s total=%s cap=%s"):format(j.qty,tostring(arg),total,j.cap))
            return reset("Unit price and stack total failed the cutoff check. Request a new quote.")
        end
        if j.state=="quoted" and j.total~=total then return reset("The displayed price changed. Request a new quote.") end
        clearMisses()
        j.quotedUnit,j.total = arg,total
        ready("quoted", j.qty, total, "Quoted per unit: "..GetMoneyString(arg)..". Your cap: "..GetMoneyString(j.cap)..".")
    elseif j.state == "search" or j.state == "page" then
        if (event=="AUCTION_HOUSE_NEW_RESULTS_RECEIVED" and same(arg,j.key))
            or (j.commodity and event=="COMMODITY_SEARCH_RESULTS_RECEIVED" and AH.HasSearchResults(j.key))
            or (j.commodity and (event=="COMMODITY_SEARCH_RESULTS_UPDATED" or event=="COMMODITY_SEARCH_RESULTS_ADDED") and arg==j.key.itemID)
            or (not j.commodity and (event=="ITEM_SEARCH_RESULTS_UPDATED" or event=="ITEM_SEARCH_RESULTS_ADDED") and same(arg,j.key)) then
            if staleQuoteItem==j.key.itemID then staleQuoteItem=nil end
            inspect()
        end
    end
end)
