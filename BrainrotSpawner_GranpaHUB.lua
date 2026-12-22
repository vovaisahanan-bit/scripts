local version = "5.2"
local env = getgenv and getgenv() or _G
if env.__BRSpawner and type(env.__BRSpawner.Destroy) == "function" then
  pcall(env.__BRSpawner.Destroy)
end
local clonerefFn = cloneref or function(arg1) return arg1 end
local function getService(arg1) return clonerefFn(game:GetService(arg1)) end
local Players = getService("Players")
local ReplicatedStorage = getService("ReplicatedStorage")
local RunService = getService("RunService")
local TweenService = getService("TweenService")
local UserInputService = getService("UserInputService")
local HttpService = getService("HttpService")
local localPlayer = Players.LocalPlayer

local str = [=[
local bus = ...
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer
local PlayerGui = LP:WaitForChild("PlayerGui")

local function log(...)
    local t = table.pack(...)
    for i = 1, t.n do t[i] = tostring(t[i]) end
    table.insert(bus.logs, os.date("%H:%M:%S ") .. table.concat(t, " ", 1, t.n))
    if #bus.logs > 400 then table.remove(bus.logs, 1) end
end

local function try(label, fn, ...)
    local res = table.pack(xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback(nil, 2) end, ...))
    if not res[1] then log("ERROR [" .. label .. "] " .. tostring(res[2])) end
    return table.unpack(res, 1, res.n)
end

local function req(path)
    local cur = RS
    for seg in string.gmatch(path, "[^%.]+") do cur = cur and cur:FindFirstChild(seg) end
    if not cur then log("module not found: " .. path) return nil end
    local ok, m = pcall(require, cur)
    if not ok then log("require failed: " .. path .. " -> " .. tostring(m)) return nil end
    return m
end

local AnimalsData   = req("Datas.Animals") or {}
local MutationsData = req("Datas.Mutations") or {}
local TraitsData    = req("Datas.Traits") or {}
local RaritiesData  = req("Datas.Rarities") or {}
local BasesData     = req("Datas.Bases") or {}
local GameData      = req("Datas.Game") or {}
local RebirthData   = req("Datas.Rebirth") or {}
local IndexData     = req("Datas.Index") or {}
local ServerData    = req("Datas.ServerData")
local SA            = req("Shared.Animals")
local BrainrotAssets = req("Shared.BrainrotAssets")
local EggScale      = req("Shared.EggScale")
local Friends       = req("Shared.Friends")
local Updates       = req("Shared.Updates")
local BaseSkinsFlags = req("Shared.Flags.BaseSkinsFlags")
local BrainrotCard  = req("Shared.BrainrotCard")
local Trove         = req("Packages.Trove")
local FFlags        = req("Packages.FFlags")
local Spr           = req("Packages.Spr")
local ReplicatorClient = req("Packages.ReplicatorClient")
local NumberUtils   = req("Utils.NumberUtils")
local PlotController = req("Controllers.PlotController")
local FastOverheadController = req("Controllers.FastOverheadController")
local AnimalOverheadController = req("Controllers.AnimalOverheadController")
local AnimationSyncController = req("Controllers.AnimationSyncController")
local ConfirmationController = req("Controllers.ConfirmationController")
local NotificationController = req("Controllers.NotificationController")
local SoundController = req("Controllers.SoundController")
local HoverInfoController = req("Controllers.HoverInfoController")
local AnimalPrompt  = req("Classes.PlotClient.AnimalPrompt")

local AnimAnimals = RS:FindFirstChild("Animations") and RS.Animations:FindFirstChild("Animals")
local Global = Trove.new()
local Fakes, SlotFake = {}, {}
local Carry = nil
local TempPlace = {}
local updatePrompts, removeFake, render, unrender, startCarry, placeCarry, endCarry, sellFake, addCoins, pushList, unlockIndex

local function fmt(n, d) return NumberUtils:ToString(n, d) end
local function notifyError(msg) pcall(function() NotificationController:Error(msg) end) end
local function notifyOk(msg) pcall(function() NotificationController:Success(msg) end) end
local function sound(path, ...) local a = table.pack(...) pcall(function() SoundController:PlaySound(path, table.unpack(a, 1, a.n)) end) end
local function rarityWeight(r) local d = RaritiesData[r] return d and d.Weight or 1 end
local function baseGen(d) return d.Generation or (d.Price or 0) * ((GameData.Game and GameData.Game.AnimalGanerationModifier) or 0.1) end

do
    local cat = { animals = {}, mutations = {}, traits = {}, rarities = {} }
    for name, d in AnimalsData do
        if type(d) == "table" and not d.LuckyBlock and not d.Egg then
            table.insert(cat.animals, { name = name, display = d.DisplayName or name, rarity = d.Rarity or "Common", gen = baseGen(d), price = d.Price or 0, weight = rarityWeight(d.Rarity) })
        end
    end
    table.sort(cat.animals, function(a, b) if a.weight ~= b.weight then return a.weight > b.weight end; if a.gen ~= b.gen then return a.gen > b.gen end; return a.display < b.display end)
    for key, d in MutationsData do
        if type(d) == "table" then table.insert(cat.mutations, { key = key, display = d.DisplayText or key, icon = d.Icon or "", color = d.MainColor or Color3.new(1, 1, 1), modifier = d.Modifier or 0, order = d.Order or 99 }) end
    end
    table.sort(cat.mutations, function(a, b) if a.order ~= b.order then return a.order < b.order end; if a.modifier ~= b.modifier then return a.modifier < b.modifier end; return a.display < b.display end)
    for key, d in TraitsData do
        if type(d) == "table" then table.insert(cat.traits, { key = key, display = d.Display or key, icon = d.Icon or "", color = d.Color or Color3.new(1, 1, 1), modifier = d.MultiplierModifier or 0 }) end
    end
    table.sort(cat.traits, function(a, b) if a.modifier ~= b.modifier then return a.modifier > b.modifier end; return a.display < b.display end)
    for name, d in RaritiesData do cat.rarities[name] = { color = d.Color, preset = d.GradientPreset, weight = d.Weight or 1 } end
    bus.catalog = cat
end

local function cleanTraits(t) if type(t) == "table" and #t > 0 then return t end return nil end

local IndexSpecial = { Strawberry = "Strawberry Elephant", Meowl = "Meowl", Skibidi = "Skibidi Toilet", Headless = "Headless Horseman", ["John Pork"] = "John Pork", Spyder = "Spyder Elephant" }
local function canShowInIndex(name)
    local d = AnimalsData[name]
    if not d then return false end
    if d.IsEnabled and not d.IsEnabled() then return false end
    if d.HideFromIndex then return false end
    return true
end
local function indexIsComplete(ch, a3)
    if a3 == "1 OF 1" then
        local ok, en = pcall(function() return BaseSkinsFlags.OneOfOneEnabled:Get() end)
        return (ok and en) and LP:GetAttribute("HasOneOfOneBrainrot") == true
    end
    local special = IndexSpecial[a3]
    if special ~= nil then
        for _, m in ch:Get("AnimalPodiums") or {} do if typeof(m) == "table" and m.Index == special then return true end end
        return false
    end
    local idx = ch:Get("Index") or {}
    local have, total = 0, 0
    local def = a3 and IndexData[a3]
    if def and def.DisableIndex then return false end
    if def and def.Update and Updates and Updates.Methods and not Updates.Methods.IsEnabled(def.Update) then return false end
    local list = def and def.Index
    local pct
    if not list then
        for name in AnimalsData do
            if canShowInIndex(name) then
                total += 1
                local e = idx[name]
                if e and e[a3 and a3 or "Default"] then have += 1 end
            end
        end
        pct = def and def.CompletitionPercent or (if a3 ~= "Default" then 1 else 0.75)
    else
        local explicit = false
        if def.CountAllMutations == true and not def.IsMutation then
            local t = FFlags:GetInstant(("%*Timer"):format(a3), def.LimitedMutation)
            explicit = (t and t < workspace:GetServerTimeNow()) and ch:Get("Migrations.LimitedIndexProgress_v1") == true or false
        end
        for j, k in list do
            if not k.IgnoreIndexCounter then total += 1 end
            local v4 = idx[j]
            if v4 then
                local hit
                if def.CustomIndex then hit = v4[def.CustomIndex.Name]
                elseif explicit then hit = v4[a3]
                elseif def.IsMutation then hit = v4[a3]
                else hit = next(v4) ~= nil end
                if hit then have += 1 end
            end
        end
        pct = def.CompletitionPercent or (if a3 ~= "Default" then 1 else 0.75)
    end
    local need = total
    if pct ~= 1 then
        need = math.max(math.ceil(need * pct), 1)
        if def and def.CompletitionForcedAmount then need = def.CompletitionForcedAmount end
    end
    return need <= have
end

local multCache, multAt = 1, -100
local function cashMultiplier()
    if os.clock() - multAt < 5 then return multCache end
    multAt = os.clock()
    local ch = bus.chan
    if not ch then multCache = 1 return 1 end
    local ok, m = pcall(function()
        local v = 1
        local reb = ch:Get("Rebirth")
        if type(reb) == "number" and reb > 0 then local r = RebirthData[reb]; if r and r.Rewards and r.Rewards.Multiplier then v += r.Rewards.Multiplier end end
        local gp = ch:Get("Gamepass"); gp = type(gp) == "table" and gp or {}
        if gp.VIP == true then v += 0.5 end
        if gp["2x Money"] == true then v += 2 end
        local now = DateTime.now().UnixTimestamp
        local be = ch:Get("BoostExpiration"); be = type(be) == "table" and be or {}
        local a, b = be["2xMoney"], be["2xMoneyBoost"]
        if (typeof(a) == "number" and a > 0 and now < a) or (typeof(b) == "number" and b > 0 and now < b) then v += 2 end
        v += Friends:GetFriendBoostModifier(LP)
        local done = indexIsComplete(ch, nil) and 1 or 0
        for key, d in IndexData do
            if type(d) == "table" and not d.LimitedMutation and d.IsMutation then
                if indexIsComplete(ch, key) then done += 1 end
            end
        end
        v += done * 0.5
        return v
    end)
    if not ok then log("multiplier: " .. tostring(m)) m = 1 end
    multCache = m
    return m
end

local function calcGen(index, mutation, traits, withPlayer)
    local d = AnimalsData[index]
    if not d then return 0 end
    local v, mod, sleepy = baseGen(d), 1, false
    if mutation and MutationsData[mutation] then mod += MutationsData[mutation].Modifier or 0 end
    for _, t in cleanTraits(traits) or {} do
        local td = TraitsData[t]
        if td then if t ~= "Sleepy" then mod += td.MultiplierModifier or 0 else sleepy = true end end
    end
    v *= mod
    if sleepy then v *= 0.5 end
    if withPlayer then v *= cashMultiplier() end
    return math.round(v)
end

local function getPlot()
    local ok, p = pcall(function() return PlotController:GetMyPlot() end)
    if ok and p and p.PlotModel and p.PlotModel.Parent then return p end
    return nil
end
local function podium(plot, slot)
    local pods = plot.PlotModel:FindFirstChild("AnimalPodiums")
    return pods and pods:FindFirstChild(tostring(slot))
end
local function maxAnimals(plot)
    if bus.chan then
        local ok, mine = pcall(function() return plot:GetOwner() == LP end)
        if ok and mine then
            local okR, reb = pcall(function() return bus.chan:Get("Rebirth") end)
            local br = okR and BasesData[reb]
            if br and br.MaxAnimals then return br.MaxAnimals end
        end
    end
    local b = BasesData[plot.PlotModel:GetAttribute("Tier")]
    return (b and b.MaxAnimals) or ((GameData.Plot and GameData.Plot.AnimalPodiums) or 10)
end
local function realList(plot)
    local ok, l = pcall(function() return plot.Channel:Get("AnimalList") end)
    return (ok and type(l) == "table") and l or {}
end
local function isSlotFree(plot, i, list)
    local pod = podium(plot, i)
    if not pod or pod:GetAttribute("DeferDisplay") then return false end
    list = list or realList(plot)
    return type(list[i]) ~= "table" and SlotFake[i] == nil
end
local function findFreeSlot(plot)
    local list = realList(plot)
    for i = 1, maxAnimals(plot) do if isSlotFree(plot, i, list) then return i end end
    return nil
end

local Money = { offset = 0, guard = false, written = {} }
local SUFFIX_VALUE = {}
for i, s in { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd", "Nod", "Vg", "Uvg", "Dvg", "Tvg" } do
    SUFFIX_VALUE[s] = 1000 ^ (i - 1)
end
local function parseMoney(txt)
    local num, suf = string.match(tostring(txt or ""), "^%$?([%d%.]+)(%a*)$")
    local mul = suf and SUFFIX_VALUE[suf]
    if not num or not mul then return nil end
    return (tonumber(num) or 0) * mul
end
local function realCoins()
    if bus.chan then local ok, c = pcall(function() return (bus.chan:Get("Coins")) end); if ok and type(c) == "number" then return c end end
    return Money.gameCoins or 0
end
local function hud()
    local lb = PlayerGui:FindFirstChild("LeftBottom")
    lb = lb and lb:FindFirstChild("LeftBottom")
    return lb and lb:FindFirstChild("Currency"), lb and lb:FindFirstChild("Cashout")
end
local function refreshMoney()
    if Money.offset == 0 and not Money.dirty then return end
    Money.guard = true
    local total = realCoins() + Money.offset
    local cur = hud()
    if cur then local txt = ("$%*"):format(fmt(total, 2)); Money.written.cur = txt; if cur.Text ~= txt then cur.Text = txt end end
    local ls = LP:FindFirstChild("leaderstats")
    local cash = ls and ls:FindFirstChild("Cash")
    if cash and cash:IsA("StringValue") then local txt = fmt(total); Money.written.cash = txt; if cash.Value ~= txt then cash.Value = txt end end
    Money.guard = false
    if Money.offset == 0 then Money.dirty = false end
end
local function hookMoney()
    local cur = hud()
    if cur and Money.hookedCur ~= cur then
        Money.hookedCur = cur
        Money.gameCoins = Money.gameCoins or parseMoney(cur.Text)
        Global:Add(cur:GetPropertyChangedSignal("Text"):Connect(function()
            if cur.Text == Money.written.cur then return end
            Money.gameCoins = parseMoney(cur.Text) or Money.gameCoins
            if Money.offset ~= 0 then refreshMoney() end
        end))
    end
    local ls = LP:FindFirstChild("leaderstats")
    local cash = ls and ls:FindFirstChild("Cash")
    if cash and Money.hookedCash ~= cash then
        Money.hookedCash = cash
        Global:Add(cash.Changed:Connect(function()
            if cash.Value == Money.written.cash then return end
            if Money.offset ~= 0 then refreshMoney() end
        end))
    end
end
local function cashoutPopup(delta)
    local _, cashout = hud()
    local tmpl = cashout and cashout:FindFirstChild("Template")
    if not tmpl then return end
    local t = tmpl:Clone()
    t.Text = ("%*$%*"):format(if not (delta > 0) then "-" else "+", fmt(math.abs(delta), 2))
    t.TextColor3 = delta < 0 and Color3.fromRGB(255, 0, 0) or Color3.fromRGB(13, 255, 0)
    t.Visible, t.Parent = true, cashout
    local ti = TweenInfo.new(5, Enum.EasingStyle.Linear)
    local tw = TweenService:Create(t, ti, { TextTransparency = 1 })
    local st = t:FindFirstChild("UIStroke")
    tw.Completed:Once(function() t:Destroy() end)
    tw:Play()
    if st then TweenService:Create(st, ti, { Transparency = 1 }):Play() end
    if delta > 0 then sound("Sounds.Sfx.Cashout") end
end
function addCoins(delta)
    if delta == 0 then return end
    hookMoney()
    Money.offset += delta
    Money.dirty = true
    refreshMoney()
    cashoutPopup(delta)
    bus.money = Money.offset
end

local function setState(p, state, cb) if p.State ~= state then p:SetState(state, cb) end end
local function killPrompt(p) pcall(function() p.ProximityPrompt:InputHoldEnd() end); pcall(function() p:Destroy() end) end
local function later(fn, ...) local args = table.pack(...); return function() task.delay(0.2, function() try("prompt action", fn, table.unpack(args, 1, args.n)) end) end end
local function linkPrompts(list)
    for _, p in list do
        p.Collector:Add(p.ProximityPrompt.PromptButtonHoldBegan:Connect(function() for _, o in list do if o ~= p then o.ProximityPrompt.Enabled = false end end end))
        p.Collector:Add(p.ProximityPrompt.PromptButtonHoldEnded:Connect(function() for _, o in list do if o ~= p then o.ProximityPrompt.Enabled = true; o:SetState(o.State) end end end))
    end
end
local function newPromptPair(slot, index, attachment)
    local p1 = AnimalPrompt.new(slot, index, attachment)
    local p2 = AnimalPrompt.new(slot, index, attachment, { KeyboardKeyCode = Enum.KeyCode.F, GamepadKeyCode = Enum.KeyCode.ButtonY, UIOffset = Vector2.new(0, -72) })
    p1:SetState("None"); p2:SetState("None")
    p1.ProximityPrompt:SetAttribute("BRS", true); p2.ProximityPrompt:SetAttribute("BRS", true)
    local pair = { p1, p2 }
    linkPrompts(pair)
    return pair
end
local function isBusy() return LP:GetAttribute("IsTrading") == true or LP:GetAttribute("IsDuelSelecting") == true end

function updatePrompts()
    local plot = getPlot()
    local blocked = isBusy() or (ServerData and (ServerData.IsDuelsServer() or ServerData.IsTradePlaza()))
    local realGrab = false
    if plot and LP:GetAttribute("Stealing") then
        for i, e in realList(plot) do
            if type(e) == "table" and e.Steal == LP.UserId then realGrab = true; bus.realGrab = { slot = i, at = os.clock() }; break end
        end
    end
    if realGrab and Carry and bus.realGrab then
        local f, slot = Carry.fake, bus.realGrab.slot
        endCarry()
        if Fakes[f.uid] == f and slot ~= f.slot then
            unrender(f)
            if SlotFake[f.slot] == f then SlotFake[f.slot] = nil end
            f.slot, SlotFake[slot], f.stolen = slot, f, false
            local ok, why = render(f)
            if not ok then log("swap visual->real: " .. tostring(why)) end
        else
            f.stolen = false
            if f.updateVisibility then f.updateVisibility() end
        end
        pushList()
    end
    blocked = blocked or realGrab
    local patched = bus.swapPatched or {}; bus.swapPatched = patched
    local want = {}
    if Carry and plot and not blocked then
        local list = realList(plot)
        for i = 1, maxAnimals(plot) do
            local e = list[i]
            local pod = type(e) == "table" and not e.Steal and not e.Machine and podium(plot, i)
            local att = pod and pod:FindFirstChild("Base") and pod.Base:FindFirstChild("Spawn") and pod.Base.Spawn:FindFirstChild("PromptAttachment")
            for _, pp in att and att:GetChildren() or {} do
                if pp:IsA("ProximityPrompt") and not pp:GetAttribute("BRS") then
                    local st = pp:GetAttribute("State")
                    if st == "Grab" or st == "Sell" then
                        want[pp] = true
                        if not patched[pp] then patched[pp] = { text = pp.ActionText, slot = i } end
                        if st == "Grab" then if pp.ActionText ~= "Place" then pp.ActionText = "Place" end elseif pp.Enabled then pp.Enabled = false end
                    end
                end
            end
        end
    end
    for pp, o in patched do
        if not want[pp] then
            patched[pp] = nil
            if pp.Parent then
                local st = pp:GetAttribute("State")
                if st == "Grab" and pp.ActionText == "Place" then pp.ActionText = o.text end
                if st == "Sell" or st == "Grab" then pp.Enabled = true end
            end
        end
    end
    if Carry and plot and not blocked then
        local list = realList(plot)
        for i = 1, maxAnimals(plot) do
            if not TempPlace[i] and isSlotFree(plot, i, list) then
                local pod = podium(plot, i)
                local att = pod and pod:FindFirstChild("Base") and pod.Base:FindFirstChild("Spawn") and pod.Base.Spawn:FindFirstChild("PromptAttachment")
                if att then TempPlace[i] = newPromptPair(i, ("None_%*"):format(i), att) end
            end
        end
    end
    for i, pair in TempPlace do
        if not Carry or blocked or not plot or not isSlotFree(plot, i) then
            for _, p in pair do killPrompt(p) end
            TempPlace[i] = nil
        else
            setState(pair[1], "Place", later(placeCarry, i)); setState(pair[2], "None")
        end
    end
    for _, f in Fakes do
        local pr = f.prompts
        if pr then
            if blocked or (f.fuse and Carry) then setState(pr[1], "None"); setState(pr[2], "None")
            elseif f.fuse then setState(pr[1], "Return", later(function() if bus.fuseReturn then bus.fuseReturn(f) end end)); setState(pr[2], "None")
            elseif Carry then setState(pr[1], "Place", later(placeCarry, f.slot)); setState(pr[2], "None")
            else setState(pr[1], "Grab", later(startCarry, f)); setState(pr[2], "Sell", later(sellFake, f)) end
        end
    end
end

function render(f)
    local plot = getPlot()
    if not plot then return false, "База не найдена" end
    local pod = podium(plot, f.slot)
    local spawnPart = pod and pod:FindFirstChild("Base") and pod.Base:FindFirstChild("Spawn")
    if not spawnPart then return false, "Подиум не найден" end
    local src = BrainrotAssets.getModel(f.index, 20)
    if not src then return false, "Модель не загрузилась" end
    if Fakes[f.uid] ~= f or SlotFake[f.slot] ~= f then return false, "Отменено" end

    local tr = Trove.new(); f.trove = tr
    local isTP = ServerData.IsTradePlaza()
    local m = src:Clone()
    for _, d in m:GetDescendants() do
        if d:IsA("BasePart") then d.CanCollide, d.CanQuery, d.CanTouch, d.Massless = false, false, false, true; if isTP then d.CastShadow = false end end
    end
    m.Parent = plot.PlotModel; m.PrimaryPart.Anchored = true; tr:Add(m); f.model = m
    if f.mutation then local r = SA:ApplyMutation(m, f.index, f.mutation); if r then tr:Add(r) end; m:SetAttribute("Mutation", f.mutation) end
    m:PivotTo(spawnPart:GetPivot())
    local ext = m:GetExtentsSize()
    local traits = cleanTraits(f.traits)
    if traits then local r = SA:ApplyTraits(m, f.index, traits); if r then tr:Add(r) end end
    local parts = {}
    for _, d in m:GetDescendants() do if d:IsA("BasePart") and not d:HasTag("PhantomPart") and not d:HasTag("PhantomEyesPart") then table.insert(parts, d) end end
    m:PivotTo(spawnPart:GetPivot())
    local scale = (if not isTP then 1 else 0.27) * EggScale.GetEggScale(f.index)
    if scale ~= 1 then m:ScaleTo(m:GetScale() * scale) end
    if FFlags:GetInstant("Optimisation.HumanoidBrainrotModels", ServerData.IsNewPlayersServer()) then
        local old = m:FindFirstChild("AnimationController"); if old then old:Destroy() end
        local h = Instance.new("Humanoid", m); Instance.new("Animator", h)
        h.Name, h.EvaluateStateMachine, h.DisplayDistanceType, h.PlatformStand, h.Parent = "AnimationController", false, Enum.HumanoidDisplayDistanceType.None, true, m
    end
    local ac = m:FindFirstChild("AnimationController")
    local animator = ac and ac:FindFirstChild("Animator")
    local folder = AnimAnimals and AnimAnimals:FindFirstChild(f.index)
    local idle = folder and folder:FindFirstChild("Idle")
    if isTP then
        if idle and animator then
            task.spawn(function()
                local tk = animator:LoadAnimation(idle); tk:Play(0)
                local w = 0; while tk.Length == 0 and w < 5 do w += task.wait() end
                task.wait(); if f.model ~= m then return end
                local bones = {}; for _, b in m:GetDescendants() do if b:IsA("Bone") then bones[b] = b.Transform end end
                local c = m:FindFirstChild("AnimationController"); if c then c:Destroy() end
                for b, t in bones do b.Transform = t end
            end)
        end
    elseif idle and animator then
        local tk = animator:LoadAnimation(idle); tk.Looped = true; tk:Play()
        local stop = AnimationSyncController:Add(tk)
        tr:Add(function() stop(); tk:Stop(0); tk:Destroy() end)
    end

    local def = AnimalsData[f.index]
    local att = m:FindFirstChild("OVERHEAD_ATTACHMENT", true)
    if not att then att = tr:Add(Instance.new("Attachment")); att.CFrame = CFrame.new(0, ext.Y * 0.75 * scale * (def and def.OverheadYOffsetModifier or 1), 0); att.Parent = spawnPart end
    local ovh, ovhClean = FastOverheadController.createFastOverhead({ adornee = att, guiTemplate = FastOverheadController.GuiTemplates.AnimalOverhead })
    tr:Add(ovhClean); f.overhead = ovh
    local labels = {}; for _, c in ovh:GetChildren() do if c:IsA("TextLabel") then table.insert(labels, c) end end
    local genText = ("$%*/s"):format(fmt(calcGen(f.index, f.mutation, traits, false)))
    local Generation = ovh:FindFirstChild("Generation")
    local function updateOverhead()
        if not Generation then return end
        Generation.Text = genText; Generation.Visible = genText ~= "" and not (def and def.HideGeneration)
    end
    f.updateOverhead = updateOverhead
    AnimalOverheadController:Populate({ Overhead = ovh, Index = f.index, Traits = traits, Mutation = f.mutation, Player = LP, Trove = tr })
    local banner = ovh:FindFirstChild("1OF1Banner")
    if banner then
        banner.Visible = f.oneOfOne == true
        tr:Add(banner:GetPropertyChangedSignal("Visible"):Connect(function()
            local want = f.oneOfOne == true
            if banner.Visible ~= want then banner.Visible = want end
        end))
    end
    updateOverhead()
    tr:Add(plot.PlotModel:GetAttributeChangedSignal("Nuked"):Connect(function() if plot.PlotModel:GetAttribute("Nuked") then ovh:Destroy() end end))

    local lastState = nil
    local function updateVisibility()
        local inFuse = f.fuse == true and not f.stolen
        local stolen = f.stolen == true or inFuse
        local key = if f.stolen then "s" elseif inFuse then "f" else "n"
        if key == lastState then return end
        lastState = key; updateOverhead()
        for _, p in parts do
            local dt = p:GetAttribute("DefaultTransparency")
            if dt == nil then dt = p.Transparency; p:SetAttribute("DefaultTransparency", dt) end
            p.Transparency = (not stolen or not (p.Transparency < 1)) and dt or 0.5
        end
        for _, l in labels do
            if not l:GetAttribute("DefaultState") then l:SetAttribute("DefaultState", l.Visible) end
            if l.Name == "Stolen" then
                if inFuse then l.Text, l.TextColor3 = "IN FUSE", Color3.fromRGB(0, 140, 255)
                else l.Text, l.TextColor3 = "STOLEN", Color3.fromRGB(255, 0, 4) end
            end
            if not stolen then l.Visible = (l.Name ~= "Stolen") and l:GetAttribute("DefaultState") or false
            elseif l.Name == "Stolen" then l.Visible = inFuse
            else l.Visible = false end
        end
    end
    f.updateVisibility = updateVisibility; updateVisibility()

    f.cash = nil
    if not isTP and not ServerData.IsDuelsServer() then
        local claim = pod:FindFirstChild("Claim")
        local main = claim and claim:FindFirstChild("Main")
        if main then
            local g, gClean = FastOverheadController.createFastOverhead({ adornee = main, guiTemplate = FastOverheadController.GuiTemplates.CashPad })
            tr:Add(gClean); f.cash = g
        end
        local hb = claim and claim:FindFirstChild("Hitbox")
        if hb then
            tr:Add(hb.Touched:Connect(function(hit)
                if hit.Name ~= "HumanoidRootPart" or Players:GetPlayerFromCharacter(hit.Parent) ~= LP or SlotFake[f.slot] ~= f or Fakes[f.uid] ~= f then return end
                local now = workspace:GetServerTimeNow()
                local gen = calcGen(f.index, f.mutation, f.traits, true)
                local amount = math.floor(now - f.lastCollect) * gen + math.floor((f.offlineGain or 0) * gen)
                f.lastCollect, f.offlineGain = now, nil
                if amount > 0 then addCoins(amount) end
                if f.updateClaim then f.updateClaim() end
            end))
        end
        f.updateClaim = function()
            local g = f.cash; if not g or not g.Parent then return end
            local gen = calcGen(f.index, f.mutation, f.traits, true)
            local amount = math.floor(workspace:GetServerTimeNow() - f.lastCollect) * gen
            local ca = g:FindFirstChild("CollectAmount"); if ca then ca.Text = ("$%*"):format(fmt(amount)) end
            local off = g:FindFirstChild("Offline")
            if off then
                if f.offlineGain then off.Text = ("(Offline Cash: <font color=\"#73ff00\">$%*</font>)"):format(fmt(f.offlineGain * gen)) end
                off.Visible = f.offlineGain ~= nil
            end
            g.Enabled = true
        end
        f.updateClaim()
    end

    f.prompts = nil
    if not isTP then
        local att2 = spawnPart:FindFirstChild("PromptAttachment")
        if att2 then
            local pair = newPromptPair(f.slot, f.index, att2)
            f.prompts = pair
            tr:Add(function() for _, p in pair do killPrompt(p) end; if f.prompts == pair then f.prompts = nil end end)
        end
    end
    f.spawnPart = spawnPart
    return true
end

function unrender(f)
    if f.trove then local tr = f.trove; f.trove = nil; pcall(function() tr:Destroy() end) end
    f.model, f.prompts, f.cash, f.overhead, f.updateVisibility, f.updateOverhead, f.updateClaim = nil, nil, nil, nil, nil, nil, nil
end

function pushList()
    local list = {}
    for _, f in Fakes do
        local d = AnimalsData[f.index]
        table.insert(list, {
            uid = f.uid, index = f.index, display = d and d.DisplayName or f.index, rarity = d and d.Rarity or "Common",
            mutation = f.mutation, traits = table.clone(f.traits), slot = f.slot, oneOfOne = f.oneOfOne == true,
            oneMode = if f.forceOne == true then "on" elseif f.forceOne == false then "off" else "auto",
            exist = bus.existCount and bus.existCount(f.index, f.mutation) or nil,
            gen = calcGen(f.index, f.mutation, f.traits, false), stolen = f.stolen == true, fuse = f.fuse == true,
        })
    end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    bus.fakesList = list
    bus.evt:Fire("fakes")
end

function removeFake(f)
    if Carry and Carry.fake == f then endCarry() end
    unrender(f)
    Fakes[f.uid] = nil
    if SlotFake[f.slot] == f then SlotFake[f.slot] = nil end
    if bus.tradeRemove then bus.tradeRemove(f.uid) end
    pushList(); updatePrompts()
end

local function moveFake(f, slot)
    unrender(f)
    if SlotFake[f.slot] == f then SlotFake[f.slot] = nil end
    f.slot, SlotFake[slot], f.stolen = slot, f, false
    local ok, why = render(f)
    if not ok then log("re-render failed: " .. tostring(why)) end
end

local CARRY_OFFSET = CFrame.new(0, 0, -2)
local function buildCarryModel(c, f, char, hrp)
    local m = SA:GetAnimatedModel(f.index, "Idle")
    if not m then return end
    if not m.PrimaryPart then m:Destroy() return end
    c.trove:Add(m); m.PrimaryPart.Anchored = true; m:PivotTo(hrp.CFrame * CFrame.new(0, -500, 0))
    for _, h in m:GetDescendants() do
        if h:IsA("Humanoid") then
            local ac = Instance.new("AnimationController"); ac.Name = "AnimationController"
            local an = Instance.new("Animator", ac); ac.Parent = h.Parent; h:Destroy()
            local idle = AnimAnimals and AnimAnimals:FindFirstChild(f.index); idle = idle and idle:FindFirstChild("Idle")
            if idle then local tk = an:LoadAnimation(idle); tk.Looped = true; tk:Play() end
        end
    end
    if f.mutation then local r = SA:ApplyMutation(m, f.index, f.mutation); if r then c.trove:Add(r) end end
    local traits = cleanTraits(f.traits)
    if traits then local r = SA:ApplyTraits(m, f.index, traits); if r then c.trove:Add(r) end end
    local s = EggScale.GetEggScale(f.index); if s ~= 1 then m:ScaleTo(m:GetScale() * s) end
    local root = m.PrimaryPart
    local function ghost(d)
        if d:IsA("BasePart") then
            d.Anchored, d.Massless, d.CanCollide, d.CanTouch, d.CanQuery = d == root, true, false, false, false
            pcall(function() d.CollisionGroup = "Animal" end)
        end
    end
    for _, d in m:GetDescendants() do ghost(d) end
    c.trove:Add(m.DescendantAdded:Connect(ghost))
    m:PivotTo(hrp.CFrame * CARRY_OFFSET)
    c.trove:Add(RunService.RenderStepped:Connect(function() if hrp.Parent and m.Parent then m:PivotTo(hrp.CFrame * CARRY_OFFSET) end end))
    local tmpl = RS:FindFirstChild("Overheads") and RS.Overheads:FindFirstChild("AnimalOverhead")
    if tmpl then
        local att = m:FindFirstChild("OVERHEAD_ATTACHMENT", true)
        if not att then att = c.trove:Add(Instance.new("Attachment")); att.CFrame = CFrame.new(0, m:GetExtentsSize().Y * 0.5, 0); att.Parent = m.PrimaryPart end
        local ovh = c.trove:Clone(tmpl)
        for _, l in ovh:GetChildren() do if l:IsA("TextLabel") then l.Visible = false end end
        ovh.Parent = att
    end
    c.model = m
end

local function playCarryAnim(c, hum)
    local CARRY_JOINTS = { RightShoulder = true, LeftShoulder = true, RightElbow = true, LeftElbow = true, RightWrist = true, LeftWrist = true, ["Right Shoulder"] = true, ["Left Shoulder"] = true }
    local folder = RS:FindFirstChild("Animations") and RS.Animations:FindFirstChild("Player")
    local anim = folder and folder:FindFirstChild("Carry")
    local char = hum.Parent
    if not (anim and char) then return end
    local arch = char.Archivable; char.Archivable = true
    local dummy = char:Clone(); char.Archivable = arch
    if not dummy then return end
    c.trove:Add(dummy); dummy.Name = "CarryPose"
    local all = dummy:GetDescendants(); table.insert(all, dummy)
    for _, d in all do
        for _, t in d:GetTags() do d:RemoveTag(t) end
        if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("BillboardGui") then d:Destroy()
        elseif d:IsA("BasePart") then d.Anchored, d.CanCollide, d.CanTouch, d.CanQuery, d.Transparency = d.Name == "HumanoidRootPart", false, false, false, 1
        elseif d:IsA("Decal") then d.Transparency = 1 end
    end
    local dh = dummy:FindFirstChildOfClass("Humanoid")
    if dh then dh.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None; pcall(function() dh.EvaluateStateMachine = false end); dh.PlatformStand = true end
    local hrpR = char:FindFirstChild("HumanoidRootPart")
    dummy:PivotTo((hrpR and hrpR.CFrame or dummy:GetPivot()) + Vector3.new(0, 250, 0)); dummy.Parent = workspace.CurrentCamera
    local animator = dh and (dh:FindFirstChildOfClass("Animator") or Instance.new("Animator", dh))
    if not animator then return end
    local tk = animator:LoadAnimation(anim); tk.Looped = true; tk:Play(0)
    local function isJoint(j) return j:IsA("Motor6D") or j:IsA("AnimationConstraint") end
    local function isArm(n)
        n = string.lower(n)
        if CARRY_JOINTS[n] then return true end
        return string.find(n, "shoulder", 1, true) or string.find(n, "elbow", 1, true) or string.find(n, "wrist", 1, true) or string.find(n, "hand", 1, true) or string.find(n, "arm", 1, true)
    end
    local function relPath(inst, root)
        local parts, cur = {}, inst
        while cur and cur ~= root do table.insert(parts, 1, cur.Name); cur = cur.Parent end
        return cur == root and table.concat(parts, "/") or nil
    end
    local realByPath = {}
    for _, j in char:GetDescendants() do if isJoint(j) then local p = relPath(j, char); if p then realByPath[p] = j end end end
    local pairs_ = {}
    for _, j in dummy:GetDescendants() do
        if isJoint(j) and isArm(j.Name) then local p = relPath(j, dummy); local real = p and realByPath[p]; if real and real.ClassName == j.ClassName then table.insert(pairs_, { j, real }) end end
    end
    local function apply() for _, p in pairs_ do p[2].Transform = p[1].Transform end end
    local rsPose = "BRCarryPose" .. tostring(c.fake and c.fake.uid or "")
    RunService:BindToRenderStep(rsPose, Enum.RenderPriority.Last.Value + 1, apply)
    c.trove:Add(RunService.Stepped:Connect(apply))
    c.trove:Add(function()
        pcall(function() RunService:UnbindFromRenderStep(rsPose) end)
        pcall(function() tk:Stop(0); tk:Destroy() end)
        for _, p in pairs_ do pcall(function() p[2].Transform = CFrame.identity end) end
    end)
end

local BackpackController = req("Controllers.BackpackController")
local function setToolsBlocked(blocked)
    if not BackpackController then return end
    pcall(function()
        local free = not blocked and not LP:GetAttribute("BlockTools") and not LP:GetAttribute("Stealing")
            and not LP:GetAttribute("CartSeated") and not LP:GetAttribute("TrainSeated")
            and not LP:GetAttribute("SleighSeated") and not RS:GetAttribute("InTrainTravelCutscene")
        BackpackController:SetEnabled("BlockTools", free)
    end)
end

function endCarry()
    local c = Carry; if not c then return end
    Carry = nil; pcall(function() c.trove:Destroy() end)
    local hum = c.hum
    if hum and hum.Parent then
        if c.ws and math.abs(hum.WalkSpeed - c.wsSet) < 0.01 then hum.WalkSpeed = c.ws end
        if c.jp and hum.UseJumpPower and math.abs(hum.JumpPower - c.jpSet) < 0.01 then hum.JumpPower = c.jp end
        if c.jh and not hum.UseJumpPower and math.abs(hum.JumpHeight - c.jhSet) < 0.01 then hum.JumpHeight = c.jh end
    end
    for i, pair in TempPlace do for _, p in pair do killPrompt(p) end; TempPlace[i] = nil end
end

function startCarry(f)
    if Carry or Fakes[f.uid] ~= f then return end
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return end
    local c = { fake = f, trove = Trove.new(), hum = hum }
    Carry = c; f.stolen = true
    if f.updateVisibility then f.updateVisibility() end
    try("carry model", buildCarryModel, c, f, char, hrp)
    try("carry anim", playCarryAnim, c, hum)
    if char:FindFirstChildOfClass("Tool") then hum:UnequipTools() end
    setToolsBlocked(true); c.trove:Add(function() setToolsBlocked(false) end)
    local function lockStat(prop, key)
        c[key] = hum[prop]; c[key .. "Set"] = c[key] * 0.6; hum[prop] = c[key .. "Set"]
        c.trove:Add(hum:GetPropertyChangedSignal(prop):Connect(function()
            local v = hum[prop]
            if Carry ~= c or math.abs(v - c[key .. "Set"]) < 0.01 then return end
            c[key] = v; c[key .. "Set"] = v * 0.6; hum[prop] = c[key .. "Set"]
        end))
    end
    local okSA, saOn = pcall(function() local m = req("Shared.ServerAuthority"); return m ~= nil and m.isEnabled() == true end)
    saOn = okSA and saOn
    if not saOn then
        lockStat("WalkSpeed", "ws")
        if hum.UseJumpPower then lockStat("JumpPower", "jp") else lockStat("JumpHeight", "jh") end
        bus.carryC = c; c.trove:Add(function() if bus.carryC == c then bus.carryC = nil end end)
    end
    local normalSpeed = hum.WalkSpeed
    c.trove:Add(hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function() if saOn and hum.WalkSpeed > 0 then normalSpeed = hum.WalkSpeed end end))
    local function stealSpeed() return normalSpeed * 0.6 end
    local rsName = "BRCarrySlow" .. tostring(f.uid)
    local lastSet, lastOrig, k = nil, Vector3.zero, 0.6
    RunService:BindToRenderStep(rsName, Enum.RenderPriority.Input.Value + 2, function(dt)
        if Carry ~= c or not hum.Parent or not saOn then return end
        local md = hum.MoveDirection
        if lastSet and (md - lastSet).Magnitude < 1e-3 then md = lastOrig end
        if md.Magnitude < 1e-3 then lastSet = nil return end
        lastOrig = md
        local inMag = math.min(md.Magnitude, 1)
        local vel = hrp.AssemblyLinearVelocity
        local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
        if inMag > 0.95 and hum.FloorMaterial ~= Enum.Material.Air and speed > 1 then
            local ratio = math.clamp((stealSpeed() * inMag) / speed, 0.5, 2)
            k = math.clamp(k * (1 + (ratio - 1) * math.min(dt * 6, 0.3)), 0.05, 1)
        end
        lastSet = md.Unit * inMag * k; hum:Move(lastSet, false)
    end)
    c.trove:Add(function() pcall(function() RunService:UnbindFromRenderStep(rsName) end) end)
    bus.carrying = true; c.trove:Add(function() bus.carrying = false end)
    local function drop()
        if Carry == c then endCarry(); f.stolen = false; if f.updateVisibility then f.updateVisibility() end; updatePrompts(); pushList() end
    end
    c.trove:Add(hum.Died:Connect(drop)); c.trove:Add(LP.CharacterRemoving:Connect(drop))
    updatePrompts(); pushList()
end

function placeCarry(slot)
    local c = Carry; if not c then return end
    local f = c.fake; endCarry(); if Fakes[f.uid] ~= f then return end
    local plot = getPlot(); local other = SlotFake[slot]
    if slot == f.slot or not plot then f.stolen = false; if f.updateVisibility then f.updateVisibility() end
    elseif other and other ~= f then
        local a, b = f.slot, slot; unrender(f); unrender(other)
        f.slot, other.slot, SlotFake[a], SlotFake[b], f.stolen, other.stolen = b, a, other, f, false, false
        render(f); render(other)
    elseif isSlotFree(plot, slot) then moveFake(f, slot)
    else f.stolen = false; if f.updateVisibility then f.updateVisibility() end end
    updatePrompts(); pushList()
end

function sellFake(f)
    if Fakes[f.uid] ~= f then return end
    local def = AnimalsData[f.index]
    if def and SA:GetRarityWeight(def.Rarity) >= 5 then
        if ConfirmationController:IsInPrompt() then return end
        if not ConfirmationController:Show(("Do you want to sell %*?"):format(f.index)) then return end
    end
    if Fakes[f.uid] ~= f then return end
    local value = SA:GetSellValue(f.index)
    removeFake(f); addCoins(value)
end

local Unit = Vector3.new(-1, 0.25, -1).Unit
local LIFT = { ["Tacorita Bicicleta"] = 0.5, ["W or L"] = 0.5, ["25"] = 0.5, ["Cocoa Assassino"] = 0.5, ["Los Jolly Combinasionas"] = 0.5, ["Bunny Bunny Bunny Sahur"] = 0.5, ["S'more Serat"] = 0.5, ["Boppin Bunny"] = 0.65, ["Queen Bee"] = 0.4 }
local function buildPreview(sel)
    local token = sel.token
    local function stale() return bus.previewWant ~= token end
    if not sel.index then bus.preview = { token = token }; bus.evt:Fire("preview", token); return end
    local src = BrainrotAssets.getModel(sel.index, 20)
    if stale() then return end
    if not src then bus.preview = { token = token, err = "Модель недоступна" }; bus.evt:Fire("preview", token); return end
    local wm = Instance.new("WorldModel"); local m = src:Clone(); m.Parent = wm
    if sel.mutation then SA:ApplyMutation(m, sel.index, sel.mutation, true) end
    local _, size = SA:GetBoundingBox(sel.index, m)
    if typeof(size) ~= "Vector3" then local _, s2 = m:GetBoundingBox(); size = s2 end
    local zoom = SA:GetZoom(sel.index, 0.75)
    local focus = LIFT[sel.index] and (m:GetPivot() + Vector3.new(0, size.Y * LIFT[sel.index], 0)) or (m.PrimaryPart and m.PrimaryPart.CFrame or m:GetPivot())
    if sel.index == "Tosto Dino" then focus = focus * CFrame.new(0, 0, -1.75) end
    local mx = math.max(size.X, size.Y, size.Z)
    local cam = CFrame.new((focus * CFrame.new(Unit * (mx * 0.5 / math.tan(math.rad(25)) * zoom + mx * 0.7))).Position, focus.Position)
    local traits = cleanTraits(sel.traits)
    if traits then SA:ApplyTraits(m, sel.index, traits); task.wait(0.15) else task.wait() end
    if stale() then wm:Destroy() return end
    for _, rc in m:GetDescendants() do
        if rc:IsA("RigidConstraint") then
            local a0, a1 = rc.Attachment0, rc.Attachment1; local p0 = a0 and a0.Parent
            if p0 and p0:IsA("BasePart") and a1 and a1.Parent then
                p0.CFrame = a1.WorldCFrame * a0.CFrame:Inverse(); local p1 = a1.Parent
                if p1:IsA("BasePart") then local w = Instance.new("WeldConstraint"); w.Part0, w.Part1, w.Parent = p1, p0, p0 end
            end
        end
    end
    local copy = m:Clone(); wm:Destroy()
    for _, d in copy:GetDescendants() do if d:IsA("LuaSourceContainer") then d:Destroy() else for _, t in d:GetTags() do d:RemoveTag(t) end end end
    for _, t in copy:GetTags() do copy:RemoveTag(t) end
    local world = Instance.new("WorldModel"); copy.Parent = world
    if stale() then world:Destroy() return end
    bus.preview = { token = token, world = world, model = copy, cam = cam, focus = focus.Position, index = sel.index }
    bus.evt:Fire("preview", token)
end

local Trade = { cards = {}, selected = {}, tradeId = nil, accepted = false, change = 0, guard = false, realPartner = nil, lastOtherBrainrot = nil, offerSeq = {}, offerSeqN = 0, labels = {} }
local tradeRep = ReplicatorClient and ReplicatorClient.get(("Trade_%*"):format(LP.UserId))
local function tradeGui() local g = PlayerGui:FindFirstChild("TradeLiveTrade"); return g and g:FindFirstChild("TradeLiveTrade") end
local function tradeData() if not tradeRep then return nil end; local ok, d = pcall(function() return tradeRep:TryIndex({ "active", "data" }) end); return ok and type(d) == "table" and d or nil end
local function rtt() local ok, p = pcall(function() return LP:GetNetworkPing() end); p = (ok and type(p) == "number") and p or 0.1; return math.clamp(p * 1.5 + 0.03, 0.06, 1.5) end
local function clearCard(uid) local c = Trade.cards[uid]; if c then Trade.cards[uid] = nil; pcall(function() c.trove:Destroy() end) end; Trade.selected[uid] = nil end
bus.tradeRemove = clearCard
local function clearAllCards() for uid in Trade.cards do clearCard(uid) end; Trade.selected = {} end
local function selCount() local n = 0; for uid in Trade.selected do if Fakes[uid] then n += 1 end end; return n end
local function fakeCount() local n = 0; for _ in Fakes do n += 1 end; return n end
local function slotLabel(gui, side) local s = gui:FindFirstChild(side); return s and s:FindFirstChild("BaseSlots") end
local function writeSlots(lbl, delta)
    local st = Trade.labels[lbl]; if not st then return end
    local a, b = string.match(st.game or "", "^(%d+)/(%d+)$"); if not a then return end
    local v = tonumber(a) + delta; local txt = ("%*/%*"):format(v, b); st.mine = txt
    if lbl.Text ~= txt then lbl.Text = txt end
    lbl.TextColor3 = if not (tonumber(b) < v) then Color3.new(1, 1, 1) else Color3.fromRGB(255, 70, 70)
end
local function adjustBaseSlots(gui)
    local your, other = slotLabel(gui, "Your"), slotLabel(gui, "Other")
    if your then writeSlots(your, fakeCount() - selCount()) end
    if other then writeSlots(other, selCount()) end
end
local function hookSlotLabel(gui, lbl)
    if not lbl or Trade.labels[lbl] then return end
    local st = { game = lbl.Text }; Trade.labels[lbl] = st
    Global:Add(lbl:GetPropertyChangedSignal("Text"):Connect(function() if lbl.Text == st.mine or bus.simOpen then return end; st.game = lbl.Text; adjustBaseSlots(gui) end))
end
local function hookTradeGui(gui)
    if Trade.hooked == gui then return end; Trade.hooked = gui
    hookSlotLabel(gui, slotLabel(gui, "Your")); hookSlotLabel(gui, slotLabel(gui, "Other"))
    local timer = gui:FindFirstChild("Other") and gui.Other:FindFirstChild("Timer")
    if timer then Global:Add(timer:GetPropertyChangedSignal("Text"):Connect(function() if timer.Text == Trade.timerMine then return end; if Trade.cooling then Trade.applyCooldown(gui) end end)) end
end
local function tradeSides(d)
    local users, players, mine, other = type(d.users) == "table" and d.users or {}, type(d.players) == "table" and d.players or {}, nil, nil
    for k, uid in users do if uid == LP.UserId then mine = players[k] else other = players[k] end end
    return mine, other
end
local function offerCount(p) local n = 0; if p and type(p.offer) == "table" and type(p.offer.brainrots) == "table" then for _ in p.offer.brainrots do n += 1 end end; return n end
local function otherHasRoom(d) local mine, other = tradeSides(d); if not other or type(other.emptySlots) ~= "number" then return true end; return offerCount(mine) + selCount() + 1 <= other.emptySlots + offerCount(other) end
function Trade.applyCooldown(gui)
    local left = Trade.change + 5 - workspace:GetServerTimeNow()
    local other = gui:FindFirstChild("Other")
    local timer, btn = other and other:FindFirstChild("Timer"), other and other:FindFirstChild("ReadyButton")
    if left <= 0 then Trade.cooling = false; if Trade.blocker then Trade.blocker.Visible = false end; return end
    Trade.cooling = true
    if timer then local txt = ("⏰%*s Left"):format((math.floor(left * 10)) / 10); Trade.timerMine = txt; if timer.Text ~= txt then timer.Text = txt end end
    if btn then
        pcall(function() Spr.target(btn, 1, 5, { BackgroundColor3 = Color3.fromRGB(112, 112, 112) }) end)
        if not Trade.blocker or Trade.blocker.Parent ~= btn then
            local b = Instance.new("TextButton"); b.Name, b.BackgroundTransparency, b.Text, b.Size, b.ZIndex, b.AutoButtonColor, b.Parent = "Blocker", 1, "", UDim2.fromScale(1, 1), 50, false, btn
            Trade.blocker = b; Global:Add(b)
        end
        Trade.blocker.Visible = true
    end
end
local function applyCard(c, uid, tabActive, allReady)
    local sel = Trade.selected[uid] == true
    local spacer = c.frame:FindFirstChild("Spacer")
    if spacer then
        local showSel = sel and not allReady
        spacer.BackgroundColor3 = if not c.isOneOfOne then (if not showSel then Color3.fromRGB(35, 45, 50) else Color3.fromRGB(15, 50, 15)) else BrainrotCard.OneOfOneBackground
        local st = spacer:FindFirstChild("UIStroke")
        if st then st.Color = if not showSel then (if not c.isOneOfOne then Color3.new(0,0,0) else BrainrotCard.OneOfOneStroke) else Color3.fromRGB(0, 255, 0) end
    end
    if allReady then c.frame.Visible, c.frame.LayoutOrder = sel, 0
    else c.frame.Visible = tabActive or sel; c.frame.LayoutOrder = if tabActive then c.order + 1000000 else c.order end
end
local function makeCard(gui, f)
    local sf = gui.Your:FindFirstChild("ScrollingFrame"); local tmpl = sf and sf:FindFirstChild("Template"); if not tmpl then return end
    local tr = Trove.new(); local frame = tr:Clone(tmpl); frame.Name, frame.Visible = ("Selection_Brainrot_%*"):format(f.uid), false
    local record = { Index = f.index, Mutation = f.mutation, Traits = cleanTraits(f.traits), UUID = f.uid, OneOfOne = f.oneOfOne == true }
    BrainrotCard.Render(frame, record, tr, "LiveTrade"); frame.Parent = sf
    local c = { frame = frame, trove = tr, order = f.slot, isOneOfOne = false }; Trade.cards[f.uid] = c
    if FFlags:GetInstant("TradeController/EnableHoverInfo", true) then tr:Add((HoverInfoController:Add(frame, function() return record.Index, record.Mutation, record.Traits end))) end
    tr:Add((BrainrotCard.ObserveOneOfOne(record, function(v) c.isOneOfOne = v; BrainrotCard.ApplyOneOfOne(frame, v) end)))
    local busy = false; local spacer = frame:FindFirstChild("Spacer")
    if spacer then
        tr:Add(spacer.Activated:Connect(function()
            if busy then return end
            local cd = bus.simCooldown and bus.simCooldown("Brainrot") or 1
            if bus.tradeClickAt and os.clock() - bus.tradeClickAt < cd then
                local m = bus.simLearned and bus.simLearned(if Trade.selected[f.uid] then "Brainrot:remove:spam" else "Brainrot:add:spam")
                if m then notifyError(m) end; return
            end
            bus.tradeClickAt, busy = os.clock(), true; sound("Sounds.Sfx.Activated"); task.wait(rtt())
            local d = tradeData()
            if Trade.cards[f.uid] == c and d then
                local adding = not Trade.selected[f.uid]
                if adding and not otherHasRoom(d) then
                    local m = bus.simLearned and (bus.simLearned("Brainrot:add:", "space") or bus.simLearned("Brainrot:add:", "slot"))
                    if m then notifyError(m) end
                else
                    Trade.selected[f.uid] = if adding then true else nil
                    Trade.change = workspace:GetServerTimeNow(); Trade.applyCooldown(gui); adjustBaseSlots(gui)
                end
            end
            busy = false
        end))
    end
    return c
end
local function extractLastOfferBrainrot(d, gui)
    local _, other = tradeSides(d)
    local brs = other and type(other.offer) == "table" and type(other.offer.brainrots) == "table" and other.offer.brainrots
    if not brs or next(brs) == nil then Trade.offerSeq, Trade.offerSeqN = {}, 0; return nil end
    Trade.offerSeq, Trade.offerSeqN = Trade.offerSeq or {}, Trade.offerSeqN or 0
    for k in brs do if not Trade.offerSeq[k] then Trade.offerSeqN += 1; Trade.offerSeq[k] = Trade.offerSeqN end end
    for k in Trade.offerSeq do if brs[k] == nil then Trade.offerSeq[k] = nil end end
    local layoutByKey = {}; local sf = gui and gui:FindFirstChild("Other") and gui.Other:FindFirstChild("ScrollingFrame")
    if sf then for _, ch in sf:GetChildren() do if ch:IsA("GuiObject") and ch.Visible and ch.Name ~= "Template" then layoutByKey[ch.Name] = ch.LayoutOrder end end end
    local bestItem, bestScore = nil, -math.huge
    for k, item in brs do
        if type(item) == "table" and (item.Index or item.index) then
            local score = (type(k) == "number" and k) or (type(item.Slot) == "number" and item.Slot) or (type(item.slot) == "number" and item.slot)
                or layoutByKey[item.UUID or item.uuid or tostring(k)] or layoutByKey["Offer_" .. (item.UUID or item.uuid or tostring(k))]
                or layoutByKey["Selection_Brainrot_" .. (item.UUID or item.uuid or tostring(k))] or Trade.offerSeq[k] or 0
            if score >= bestScore then bestScore, bestItem = score, item end
        end
    end
    if not bestItem then return nil end
    local idx, mut, traits, cleanT = bestItem.Index or bestItem.index, bestItem.Mutation or bestItem.mutation, bestItem.Traits or bestItem.traits, {}
    if type(traits) == "table" then
        for tk, tv in traits do
            if type(tk) == "number" and type(tv) == "string" then table.insert(cleanT, tv)
            elseif type(tk) == "string" and tv == true then table.insert(cleanT, tk) end
        end
    end
    return { index = idx, mutation = (type(mut) == "string" and mut ~= "" and mut ~= "Normal" and mut ~= "None") and mut or nil, traits = cleanT }
end
local function syncTrade()
    local d, gui = tradeData(), tradeGui()
    if not d or not gui then
        if Trade.tradeId then
            if Trade.accepted then for uid in Trade.selected do local f = Fakes[uid]; if f then removeFake(f) end end end
            if (Trade.realPartner or Trade.lastOtherBrainrot) and bus.onRealTradeEnd then pcall(bus.onRealTradeEnd, Trade.realPartner, Trade.lastOtherBrainrot) end
            Trade.realPartner, Trade.lastOtherBrainrot, Trade.offerSeq, Trade.offerSeqN = nil, nil, {}, 0
            clearAllCards(); Trade.tradeId, Trade.accepted, Trade.change, Trade.cooling = nil, false, 0, false
            if Trade.blocker then Trade.blocker.Visible = false end
        end
        return
    end
    if d.tradeId ~= Trade.tradeId then
        clearAllCards(); Trade.tradeId, Trade.accepted, Trade.change, Trade.cooling, Trade.realPartner, Trade.lastOtherBrainrot, Trade.offerSeq, Trade.offerSeqN = d.tradeId, false, 0, false, nil, nil, {}, 0
    end
    hookTradeGui(gui)
    local users, players = type(d.users) == "table" and d.users or {}, type(d.players) == "table" and d.players or {}
    for k, uid in users do
        if uid ~= LP.UserId then
            local p = players[k]; local pl = Players:GetPlayerByUserId(uid)
            local uname = pl and pl.Name or (type(p) == "table" and type(p.username) == "string" and p.username ~= "" and p.username) or nil
            if not uname and gui:FindFirstChild("Other") and gui.Other:FindFirstChild("Username") then
                local parsed = string.match(gui.Other.Username.Text or "", "^@?(.-)'s Offer$"); if parsed and parsed ~= "" then uname = parsed end
            end
            if uname then Trade.realPartner = { name = uname, userId = uid } end
        end
    end
    local allReady, allAccepted = next(players) ~= nil, next(players) ~= nil
    for _, p in players do if not p.ready then allReady = false end; if not p.accepted then allAccepted = false end end
    if allAccepted or d.isProcessing then Trade.accepted = true end
    if not d.isProcessing then Trade.lastOtherBrainrot = extractLastOfferBrainrot(d, gui) end
    local sb = gui:FindFirstChild("Side Buttons"); local btn = sb and sb:FindFirstChild("Brainrots"); local tabActive = true
    if btn then local c3 = btn.BackgroundColor3; tabActive = math.abs(c3.R * 255 - 81) < 6 and math.abs(c3.G * 255 - 158) < 6 and math.abs(c3.B * 255 - 86) < 6 end
    for uid, f in Fakes do if not Trade.cards[uid] then try("trade card", makeCard, gui, f) end end
    for uid, c in Trade.cards do if not Fakes[uid] then clearCard(uid) else c.order = Fakes[uid].slot; applyCard(c, uid, tabActive, allReady) end end
    if Trade.cooling then Trade.applyCooldown(gui) end
    if next(Fakes) then adjustBaseSlots(gui) end
end

local IndexSeen = {}
local function liveIndex() local ch = bus.chan; if not ch then return nil end; local ok, idx = pcall(function() return (ch:Get("Index")) end); if not ok or type(idx) ~= "table" or table.isfrozen(idx) then return nil end; return idx end
local function markSeen(name, key) IndexSeen[name] = IndexSeen[name] or {}; IndexSeen[name][key] = true end
local function ensureIndex(name, key)
    local idx = liveIndex(); if not idx or not AnimalsData[name] then return end
    local e = idx[name]; if type(e) ~= "table" then e = {}; idx[name] = e end
    if not tonumber(e[key]) or tonumber(e[key]) < 1 then e[key] = 1 end; multAt = -100
end
function unlockIndex(f)
    local key = f.mutation or "Default"; markSeen(f.index, key)
    local idx = liveIndex(); if not idx then return end
    local e = idx[f.index]; if type(e) ~= "table" then e = {}; idx[f.index] = e end
    e[key] = (tonumber(e[key]) or 0) + 1; multAt = -100
end

local singletonRep = ReplicatorClient and ReplicatorClient.get("SingletonBrainrotMutations")
local existRep = ReplicatorClient and ReplicatorClient.get("PublicExistCounts")
local function existCount(index, mutation)
    local ok, n = pcall(function() local e = existRep:TryIndex({ "data", index }); local muts = type(e) == "table" and e.mutations; return type(muts) == "table" and muts[mutation or "None"] or nil end)
    return ok and tonumber(n) or nil
end
bus.existCount = existCount
task.spawn(function()
    if not existRep or (ServerData and ServerData.IsDuelsServer and ServerData.IsDuelsServer()) then return end
    while not bus.dead do bus.wantExist = true; task.wait(60) end
end)
local function isSingleton(index, mutation)
    local ok, v = pcall(function() local data = singletonRep and singletonRep.Data; return type(data) == "table" and type(data.pairs) == "table" and data.pairs[("%*:%*"):format(index, mutation or "Normal")] == true end)
    return ok and v == true
end
local function autoOneOfOne(index, mutation) return existCount(index, mutation) == 1 or isSingleton(index, mutation) end
local function setBanner(f) local b = f.overhead and f.overhead.Parent and f.overhead:FindFirstChild("1OF1Banner"); if b and b.Visible ~= (f.oneOfOne == true) then b.Visible = f.oneOfOne == true end end
local function refreshOneOfOne(f)
    local v = if f.forceOne ~= nil then f.forceOne else autoOneOfOne(f.index, f.mutation)
    if v == (f.oneOfOne == true) then return false end
    f.oneOfOne = v; setBanner(f); if bus.tradeRemove then bus.tradeRemove(f.uid) end; return true
end

local BaseSkinsMod = req("Shared.BaseSkins")
local AnimatedButton = req("Classes.AnimatedButton")
local SettingsUI = {}
local ON_BG, ON_ST = Color3.new(0.0470588, 0.466667, 0.235294), Color3.new(0.00784314, 0.219608, 0)
local OFF_BG, OFF_ST = Color3.new(0.490196, 0.435294, 0.435294), Color3.new(0.403922, 0.356863, 0.356863)
local function settingsScroll() local sg = PlayerGui:FindFirstChild("Settings"); local s = sg and sg:FindFirstChild("Settings"); local c = s and s:FindFirstChild("Content"); return c and c:FindFirstChild("ScrollingFrame"), s end
local function styleToggle(btn, on)
    local txt = btn:FindFirstChild("Text"); if txt then txt.Text = on and "On" or "Off"; local ts = txt:FindFirstChildOfClass("UIStroke"); if ts then ts.Color = on and ON_ST or OFF_ST end end
    btn.BackgroundColor3 = on and ON_BG or OFF_BG; local st = btn:FindFirstChildOfClass("UIStroke"); if st then st.Color = on and ON_ST or OFF_ST end
end
function SettingsUI.ensureRow()
    local sf = settingsScroll(); local tmpl = sf and sf:FindFirstChild("Template"); if not tmpl then return end
    local row = SettingsUI.row
    if not row or row.Parent ~= sf then
        row = tmpl:Clone(); row.Name = "GranpaHUB"; local fn = row:FindFirstChild("Function"); if fn then fn.Text = "GranpaHUB" end
        local btn = row:FindFirstChild("Buttons") and row.Buttons:FindFirstChild("Button"); if not btn then row:Destroy() return end
        row.Parent = sf; SettingsUI.row, SettingsUI.btn = row, btn
        local ok, ab = pcall(function() return AnimatedButton.new(btn) end)
        if ok and ab then pcall(function() ab:Animate() end); Global:Add(ab); Global:Add(ab.OnActivated:Connect(function() sound("Sounds.Sfx.Activated"); bus.evt:Fire("hubToggle") end))
        else Global:Add(btn.Activated:Connect(function() bus.evt:Fire("hubToggle") end)) end
        Global:Add(row)
    end
    local maxOrder = 0
    for _, c in sf:GetChildren() do if c ~= row and c:IsA("GuiObject") and c.Visible then maxOrder = math.max(maxOrder, c.LayoutOrder) end end
    row.LayoutOrder, row.Visible = maxOrder + 1, true; styleToggle(SettingsUI.btn, bus.hubVisible ~= false)
end

local function buildState()
    local now, list = workspace:GetServerTimeNow(), {}
    for _, f in Fakes do table.insert(list, { index = f.index, mutation = f.mutation, traits = table.clone(f.traits), slot = f.slot, forceOne = f.forceOne, pending = math.max(0, now - f.lastCollect), offline = f.offlineGain or 0, fuse = f.fuse, fuseAt = f.fuseAt }) end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    local seen = {}; for name, muts in IndexSeen do seen[name] = {}; for k in muts do table.insert(seen[name], k) end end
    bus.state = { fakes = list, money = Money.offset, index = seen, trade = bus.simSave and bus.simSave() or nil, fuse = bus.fuseSave and bus.fuseSave() or nil }
end
local function offlineCapSeconds()
    local t = GameData.Game and GameData.Game.OfflineMaxTime or {}; local vip = false
    pcall(function() local gp = bus.chan:Get("Gamepass"); vip = type(gp) == "table" and gp.VIP == true end)
    return (t[vip and 1 or 0] or t[0] or 60) * 60
end

local uidN = 0
local function spawnFake(sel)
    local def = AnimalsData[sel.index]; if not def then return end
    local plot = getPlot(); if not plot then notifyError("Base not found!"); bus.evt:Fire("spawnfail", "База не найдена"); return end
    local slot = findFreeSlot(plot); if not slot then notifyError("Your base is full"); bus.evt:Fire("spawnfail", "База заполнена"); return end
    uidN += 1
    local f = { uid = ("V%*%*"):format(uidN, string.sub(HttpService:GenerateGUID(false), 1, 6)), index = sel.index, mutation = sel.mutation, traits = type(sel.traits) == "table" and sel.traits or {}, slot = slot, lastCollect = workspace:GetServerTimeNow(), stolen = false }
    f.oneOfOne = autoOneOfOne(f.index, f.mutation); Fakes[f.uid], SlotFake[slot] = f, f
    local ok, why = render(f)
    if not ok then
        unrender(f); Fakes[f.uid] = nil; if SlotFake[slot] == f then SlotFake[slot] = nil end
        notifyError(("Could not load %*"):format(def.DisplayName or sel.index)); log("spawn failed: " .. tostring(why)); bus.evt:Fire("spawnfail", tostring(why)); return
    end
    unlockIndex(f); updatePrompts(); pushList(); bus.evt:Fire("spawned", f.uid, slot, sel.fromTrade == true)
end

local function deleteFake(uid)
    local f = Fakes[uid]; if not f then return end
    local def = AnimalsData[f.index]; local name = def and def.DisplayName or f.index
    if ConfirmationController:IsInPrompt() or not ConfirmationController:Show(("Do you want to delete %*?"):format(name)) or Fakes[uid] ~= f then return end
    removeFake(f); notifyOk(("%* was deleted!"):format(name))
end

local function deleteAll()
    if not next(Fakes) or ConfirmationController:IsInPrompt() or not ConfirmationController:Show("Do you want to delete ALL visual brainrots?") then return end
    local n = 0; for _, f in Fakes do removeFake(f); n += 1 end; notifyOk(("%* brainrots were deleted!"):format(n))
end

local function restoreState(saved)
    if type(saved) ~= "table" then return end
    if bus.simLoad and type(saved.trade) == "table" then try("trade save", bus.simLoad, saved.trade) end
    if bus.fuseLoad and type(saved.fuse) == "table" then try("fuse save", bus.fuseLoad, saved.fuse) end
    local plot; for _ = 1, 60 do plot = getPlot(); if plot then break end; task.wait(0.5) end
    if not plot then log("restore: plot not found") return end
    if type(saved.index) == "table" then
        for name, muts in saved.index do if type(muts) == "table" then for _, k in muts do if type(k) == "string" then markSeen(name, k); ensureIndex(name, k) end end end end
    end
    if type(saved.money) == "number" and saved.money ~= 0 then Money.offset, Money.dirty = saved.money, true; hookMoney(); refreshMoney(); bus.money = Money.offset end
    local nowUnix = DateTime.now().UnixTimestamp; local away = math.max(0, nowUnix - (tonumber(saved.savedAt) or nowUnix))
    local cap, now, n = offlineCapSeconds(), workspace:GetServerTimeNow(), 0
    for _, s in type(saved.fakes) == "table" and saved.fakes or {} do
        if type(s) == "table" and AnimalsData[s.index] then
            local list = realList(plot)
            local slot = (type(s.slot) == "number" and isSlotFree(plot, s.slot, list)) and s.slot or findFreeSlot(plot)
            if slot then
                uidN += 1
                local f = { uid = ("V%*%*"):format(uidN, string.sub(HttpService:GenerateGUID(false), 1, 6)), index = s.index, mutation = s.mutation, traits = type(s.traits) == "table" and s.traits or {}, slot = slot, stolen = false, lastCollect = now - (tonumber(s.pending) or 0) }
                if type(s.forceOne) == "boolean" then f.forceOne = s.forceOne end
                if s.fuse == true then f.fuse, f.fuseAt = true, tonumber(s.fuseAt) or 0 end
                if saved.offlineEnabled ~= false then local off = math.min((tonumber(s.offline) or 0) + away, cap); if off >= 1 then f.offlineGain = math.floor(off) end end
                Fakes[f.uid], SlotFake[slot] = f, f
                f.oneOfOne = (f.forceOne ~= nil and f.forceOne) or autoOneOfOne(f.index, f.mutation)
                local ok = select(1, try("restore " .. s.index, render, f))
                if ok and f.model then unlockIndex(f); n += 1 else unrender(f); Fakes[f.uid] = nil; if SlotFake[slot] == f then SlotFake[slot] = nil end end
            end
        end
    end
    updatePrompts(); pushList()
    if n > 0 then log(("restored %d brainrots (away %ds, cap %ds)"):format(n, away, cap)); bus.evt:Fire("restored", n, math.min(away, cap)) end
end

local SimAPI = {}
;(function()
local InterfaceController = req("Controllers.InterfaceController")
local CornerNotificationController = req("Controllers.CornerNotificationController")
local GearsMod = req("Shared.Gears")
local TradingFlags = req("Shared.Flags.TradingFlags")
local TextService = game:GetService("TextService")
local SIM_NAME, SIM_ID, DEFAULT_COOLDOWN = "Roblox", 1, 1
local SIM_TAB = { Brainrots = "Brainrot", BaseSkins = "BaseSkin", Gears = "Gear" }
local LEARNED_DEFAULT = {
    ["BaseSkin:add:spam"] = { msg = "Please wait before adding another item", gap = 0.36 }, ["BaseSkin:remove:spam"] = { msg = "Please wait before removing another item", gap = 0.35 },
    ["Brainrot:add:spam"] = { msg = "Please wait before adding another brainrot", gap = 0.19 }, ["Brainrot:remove:spam"] = { msg = "Please wait before removing another brainrot", gap = 0.36 },
    ["Gear:add:spam"] = { msg = "Please wait before adding another item", gap = 0.97 }, ["Gear:remove:spam"] = { msg = "Please wait before removing another item", gap = 0.59 },
    ["end:cancel"] = { ok = false, nameFmt = true, msg = "@%s canceled" }, ["end:complete"] = { ok = true, nameFmt = true, msg = "Trade with @%s completed! 🎉" },
}
local Sim = {
    state = "idle", partner = {}, mine = {}, cards = {}, otherCards = {}, n = 0, tab = "Brainrot", lastChange = 0,
    me = { ready = false, accepted = false }, bot = { ready = false, accepted = false }, other = { maxSlots = 10, emptySlots = 10, used = 0 },
    inflight = false, nextChange = 0, chat = {}, chatCd = 0, chatTrove = nil, lastClick = {},
    cfg = { chat = "off", botReady = "auto", botAccept = "auto", slotMode = "bot", botMax = 10, botUsed = 4, playerId = 0, botName = SIM_NAME, autoFillPartner = true, autoFillOffer = true },
    learn = table.clone(LEARNED_DEFAULT), lastReal = nil, history = {}, acceptInviteFn = nil,
}
bus.sim = { state = "idle", partner = {}, name = SIM_NAME }
local simIdCache = {}
local function simName() return Sim.cfg.botName or SIM_NAME end
local function simId() local n = simName(); if n == SIM_NAME then return SIM_ID end; local pl = Players:FindFirstChild(n); if pl and pl:IsA("Player") then return pl.UserId end; return simIdCache[string.lower(n)] or SIM_ID end
local function flag(f, def) local ok, v = pcall(function() return f:Get() end); if ok and v ~= nil then return v end; return def end
local function simTypeActive(t) if t == "Brainrot" then return true end; local ok, off = pcall(function() return FFlags:GetInstant("TradeService/GenericItemTradesDisabled", ServerData and ServerData.IsProdGame() or false) end); return not (ok and off) end
local function simAllReady() return Sim.me.ready and Sim.bot.ready end
local function simAllAccepted() return Sim.me.accepted and Sim.bot.accepted end
local function simPush()
    local list = {}; for _, p in Sim.partner do local d = AnimalsData[p.index]; table.insert(list, { key = p.key, index = p.index, display = d and d.DisplayName or p.index, mutation = p.mutation, traits = p.traits }) end
    local left = Sim.lastChange + 5 - workspace:GetServerTimeNow()
    bus.sim = { state = Sim.state, partner = list, name = simName(), cfg = table.clone(Sim.cfg), meReady = Sim.me.ready, meAcc = Sim.me.accepted, botReady = Sim.bot.ready, botAcc = Sim.bot.accepted, allReady = simAllReady(), timerOk = left <= 0, presets = table.clone(flag(TradingFlags and TradingFlags.SignPresets, {})), other = table.clone(Sim.other), lastReal = Sim.lastReal, histCount = #Sim.history }
    bus.evt:Fire("sim")
end
local function simMyBase() local plot = getPlot(); if not plot then return 0, 10 end; local max, n, list = maxAnimals(plot), 0, realList(plot); for i = 1, max do if type(list[i]) == "table" or SlotFake[i] then n += 1 end end; return n, max end
local function simPlayerBase(userId)
    local ok, plots = pcall(function() return PlotController:GetPlots() end)
    for _, pc in ok and type(plots) == "table" and plots or {} do
        local okO, owner = pcall(function() return pc:GetOwner() end)
        if okO and owner and owner.UserId == userId and pc.PlotModel then
            local max, list, used = maxAnimals(pc), realList(pc), 0
            for i = 1, max do if type(list[i]) == "table" then used += 1 end end; return max, used, owner.Name
        end
    end; return nil
end
local function simComputeOther()
    local cfg, max, used, src = Sim.cfg, nil, nil, nil
    if cfg.slotMode == "player" then max, used, src = simPlayerBase(tonumber(cfg.playerId) or 0)
    elseif cfg.slotMode == "last" and Sim.lastReal then max, used, src = Sim.lastReal.maxSlots, Sim.lastReal.maxSlots - Sim.lastReal.emptySlots, Sim.lastReal.name end
    if not max then max, used, src = math.clamp(math.floor(tonumber(cfg.botMax) or 10), 1, 100), math.floor(tonumber(cfg.botUsed) or 0), nil end
    used = math.clamp(used, 0, max); Sim.other = { maxSlots = max, emptySlots = max - used, used = used, source = src, mode = cfg.slotMode }
end
local function simOfferCount(side) local n = 0; if side == "me" then for _, it in Sim.mine do if it.type == "Brainrot" and it.selected then n += 1 end end else n = #Sim.partner end; return n end
local function simSlotsAfter() local mineN, max = simMyBase(); local yb, ob = simOfferCount("me"), simOfferCount("bot"); return mineN - yb + ob, max, Sim.other.maxSlots - Sim.other.emptySlots - ob + yb, Sim.other.maxSlots end
local function simLearned(key, pattern)
    local e = Sim.learn[key]; if e and (not pattern or string.find(string.lower(e.msg), pattern)) then return e.msg end
    if pattern then for k, v in Sim.learn do if string.sub(k, 1, #key) == key and string.find(string.lower(v.msg), pattern) then return v.msg end end end
    return nil
end
local function simSpaceError()
    local y, ymax, o, omax = simSlotsAfter()
    if y > ymax then return simLearned("Ready:", "space") or simLearned("Ready:", "slot"), ("На вашей базе будет %d/%d"):format(y, ymax) end
    if o > omax then return simLearned("Brainrot:add:", "space") or simLearned("Brainrot:add:", "slot"), ("На его базе будет %d/%d"):format(o, omax) end
    return nil
end
local function simHasOffer() if #Sim.partner > 0 then return true end; for _, it in Sim.mine do if it.selected then return true end end; return false end
local function simChanged() Sim.lastChange = workspace:GetServerTimeNow(); Sim.me.ready, Sim.me.accepted, Sim.bot.ready, Sim.bot.accepted = false, false, false, false; Sim.n += 1 end
local function simError(msg, hubWhy) if msg then notifyError(msg) else bus.evt:Fire("simfail", hubWhy) end end
local function simNotifyLearned(key, who) local e = Sim.learn[key]; if not e then return end; local msg = e.msg; if e.nameFmt then msg = msg:format(who or LP.Name) end; if e.ok then notifyOk(msg) else notifyError(msg) end end
local function simCooldown(t) local best; for k, v in Sim.learn do if string.sub(k, 1, #t + 1) == t .. ":" and string.sub(k, -5) == ":spam" and type(v.gap) == "number" then best = math.max(best or 0, v.gap) end end; return math.max(best and (best + 0.05) or 0, DEFAULT_COOLDOWN) end
bus.simCooldown = simCooldown
local function simTryLock(t, action)
    t = t or "Brainrot"
    if Sim.inflight or os.clock() < Sim.nextChange then simError(simLearned(("%*:%*:spam"):format(t, action or "add")), ("Подождите немного перед изменением (%s)"):format(t)); return false end
    Sim.inflight, Sim.lockType = true, t; return true
end
local function simUnlock() Sim.inflight = false; Sim.nextChange = os.clock() + simCooldown(Sim.lockType or "Brainrot") end

local function simFetchMine()
    local out, ch, plot = {}, bus.chan, getPlot()
    if plot then
        local list = realList(plot)
        for i = 1, maxAnimals(plot) do
            local j, f = list[i], SlotFake[i]
            if type(j) == "table" and not j.Machine and AnimalsData[j.Index] then
                table.insert(out, { type = "Brainrot", key = "R" .. i, order = i, real = true, content = ("%*:%*:%*"):format(j.Index, tostring(j.Mutation), table.concat(j.Traits or {}, ",")), record = j })
            elseif f then
                table.insert(out, { type = "Brainrot", key = "F" .. f.uid, order = i, fake = f, content = ("%*:%*:%*:%*"):format(f.index, tostring(f.mutation), table.concat(f.traits or {}, ","), tostring(f.oneOfOne)), record = { Index = f.index, Mutation = f.mutation, Traits = cleanTraits(f.traits), UUID = f.uid, OneOfOne = f.oneOfOne == true } })
            end
        end
    end
    if ch and simTypeActive("BaseSkin") then
        local inv, i = ch:Get("BaseSkinInventory"), 0
        for k, j in type(inv) == "table" and inv or {} do
            if type(k) == "string" and type(j) == "table" and type(j.SkinName) == "string" and (not BaseSkinsMod or BaseSkinsMod.IsTradable(j.SkinName)) then
                i += 1; table.insert(out, { type = "BaseSkin", key = "S" .. k, order = i, content = j.SkinName, record = { UUID = k, SkinName = j.SkinName } })
            end
        end
    end
    if ch and GearsMod and simTypeActive("Gear") then
        local ok, owned = pcall(GearsMod.ListOwned, ch)
        for i, j in ok and owned or {} do
            local id = if type(j.UUID) ~= "string" then ("name:%*"):format(j.GearName) else j.UUID
            table.insert(out, { type = "Gear", key = "G" .. id, order = i, content = j.GearName, record = { GearName = j.GearName, UUID = j.UUID } })
        end
    end
    return out
end
local function simRenderCard(frame, it, tr, ctx)
    if it.type == "Brainrot" then
        BrainrotCard.Render(frame, it.record, tr, ctx or "LiveTrade")
        if FFlags:GetInstant("TradeController/EnableHoverInfo", true) then local r = it.record; tr:Add((HoverInfoController:Add(frame, function() return r.Index, r.Mutation, r.Traits end))) end
        return
    end
    local sp = frame:FindFirstChild("Spacer"); if not sp then return end
    local vp, img = sp:FindFirstChild("ViewportFrame"), nil
    if it.type == "Gear" then sp.Title.Text, sp.Cash.Text, img = GearsMod.GetDisplayName(it.record.GearName), "Gear", GearsMod.GetImage(it.record.GearName)
    else
        sp.Title.Text, sp.Cash.Text, img = it.record.SkinName, "Base Skin", BaseSkinsMod and BaseSkinsMod.GetImage(it.record.SkinName)
        if not img and vp then local d = IndexData[it.record.SkinName]; if d and d.MainColor then vp.BackgroundColor3 = d.MainColor end end
    end
    if img and vp then
        local il = Instance.new("ImageLabel"); il.Name, il.BackgroundTransparency, il.AnchorPoint, il.Position, il.Size, il.ScaleType, il.Image, il.Parent = it.type .. "Image", 1, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1), Enum.ScaleType.Fit, img, vp
        tr:Add(il)
    end
end
local function simApplyCard(c)
    local it = c.item; local sel, allReady = it.selected == true, simAllReady(); local green = sel and not allReady
    local sp = c.frame:FindFirstChild("Spacer")
    if sp then
        sp.BackgroundColor3 = if not c.isOneOfOne then (if not green then Color3.fromRGB(35, 45, 50) else Color3.fromRGB(15, 50, 15)) else BrainrotCard.OneOfOneBackground
        local st = sp:FindFirstChild("UIStroke"); if st then st.Color = if not green then (if not c.isOneOfOne then Color3.new(0,0,0) else BrainrotCard.OneOfOneStroke) else Color3.fromRGB(0, 255, 0) end
    end
    if allReady then c.frame.Visible, c.frame.LayoutOrder = sel, c.item.order
    else c.frame.Visible = Sim.tab == it.type or sel; c.frame.LayoutOrder = if it.type ~= Sim.tab then c.item.order else c.item.order + 1000000 end
end

local simRefresh
local function simClickMine(c)
    if Sim.state ~= "open" or simAllReady() or c.busy then return end
    c.busy = true; sound("Sounds.Sfx.Activated")
    local it = c.item; local action = if it.selected then "remove" else "add"
    if not simTryLock(it.type, action) then c.busy = false return end
    task.wait(rtt()); simUnlock(); c.busy = false
    if Sim.state ~= "open" or Sim.cards[c.item.key] ~= c then return end
    it = c.item; if (if it.selected then "remove" else "add") ~= action then return end
    if action == "add" and it.type == "Brainrot" then
        local _, _, o, omax = simSlotsAfter()
        if o + 1 > omax then simError(simLearned("Brainrot:add:", "space") or simLearned("Brainrot:add:", "slot"), ("На его базе будет %d/%d"):format(o + 1, omax)); return end
    end
    it.selected = not it.selected or nil; simChanged(); simRefresh(); simPush()
end
local function simRenderMine()
    local gui = tradeGui(); local sf = gui and gui.Your:FindFirstChild("ScrollingFrame"); local tmpl = sf and sf:FindFirstChild("Template"); if not tmpl then return end
    local seen, items, byKey = {}, simFetchMine(), {}
    for _, it in Sim.mine do byKey[it.key] = it end; Sim.mine = {}
    for _, it in items do
        local old = byKey[it.key]; if old and old.content == it.content then it.selected = old.selected end
        table.insert(Sim.mine, it); seen[it.key] = true
        local c = Sim.cards[it.key]
        if c and c.item.content ~= it.content then pcall(function() c.trove:Destroy() end); Sim.cards[it.key] = nil; c = nil end
        if c then c.item = it
        else
            local tr = Trove.new(); local frame = tr:Clone(tmpl); frame.Name, frame.Visible = ("Selection_%*_%*"):format(it.type, it.key), false
            simRenderCard(frame, it, tr); frame.Parent = sf; c = { frame = frame, trove = tr, item = it, isOneOfOne = false }; Sim.cards[it.key] = c
            if it.type == "Brainrot" then tr:Add((BrainrotCard.ObserveOneOfOne(it.record, function(v) c.isOneOfOne = v; BrainrotCard.ApplyOneOfOne(frame, v); simApplyCard(c) end))) end
            local sp = frame:FindFirstChild("Spacer"); if sp then tr:Add(sp.Activated:Connect(function() task.spawn(try, "trade sim card", simClickMine, c) end)) end
        end
    end
    for k, c in Sim.cards do if not seen[k] then pcall(function() c.trove:Destroy() end); Sim.cards[k] = nil end end
    for k, it in byKey do if it.selected and not seen[k] then simChanged() break end end
end
local function simRenderOther()
    local gui = tradeGui(); local sf = gui and gui.Other:FindFirstChild("ScrollingFrame"); local tmpl = sf and sf:FindFirstChild("Template"); if not tmpl then return end
    local seen = {}
    for i, p in Sim.partner do
        seen[p.key] = true; local c = Sim.otherCards[p.key]
        if not c then
            local tr = Trove.new(); local frame = tr:Clone(tmpl); frame.Name, frame.LayoutOrder, frame.Visible = ("Offer_%*"):format(p.key), i, true
            local record = { Index = p.index, Mutation = p.mutation, Traits = cleanTraits(p.traits), UUID = p.key, OneOfOne = p.oneOfOne == true }
            simRenderCard(frame, { type = "Brainrot", record = record }, tr); frame.Parent = sf
            tr:Add((BrainrotCard.ObserveOneOfOne(record, function(v) BrainrotCard.ApplyOneOfOne(frame, v) end)))
            Sim.otherCards[p.key] = { frame = frame, trove = tr }
        else c.frame.LayoutOrder = i end
    end
    for k, c in Sim.otherCards do if not seen[k] then pcall(function() c.trove:Destroy() end); Sim.otherCards[k] = nil end end
end
local function simSlots(gui)
    local y, ymax, o, omax = simSlotsAfter()
    local your, other = gui.Your:FindFirstChild("BaseSlots"), gui.Other:FindFirstChild("BaseSlots")
    if your then your.Text, your.TextColor3 = ("%*/%*"):format(y, ymax), if not (ymax < y) then Color3.new(1,1,1) else Color3.fromRGB(255, 70, 70) end
    if other then other.Text, other.TextColor3 = ("%*/%*"):format(o, omax), if not (omax < o) then Color3.new(1,1,1) else Color3.fromRGB(255, 70, 70) end
end
local function simChatRows()
    local gui = tradeGui(); local chat = gui and gui:FindFirstChild("Chat"); if not chat then return end
    local free = Sim.cfg.chat == "free"
    local sf = (if free then chat.NormalChat else chat.RestrictedChat):FindFirstChild("ScrollingFrame"); if not sf then return end
    if Sim.chatRows then Sim.chatRows:Destroy() end
    local tr = Trove.new(); Sim.chatRows = tr
    local tYou, tOther = sf:FindFirstChild("TemplateYou"), sf:FindFirstChild("TemplateOther"); if not (tYou and tOther) then return end
    tYou.Visible, tOther.Visible = false, false
    local max, rows = flag(TradingFlags and TradingFlags.SignMaxMessages, 30), {}
    for i = math.max(1, #Sim.chat - max + 1), #Sim.chat do
        local m = Sim.chat[i]; local row = tr:Clone(if m.u == LP.UserId then tYou else tOther)
        row.Name, row.LayoutOrder, row.Label.Text, row.PlayerImage.Headshot.Image, row.Visible, row.Parent = ("Message_%*"):format(i), i, m.t, ("rbxthumb://type=AvatarHeadShot&id=%*&w=100&h=100"):format(m.u), true, sf
        table.insert(rows, { frame = row, text = m.t })
    end
    task.defer(function()
        local params = Instance.new("GetTextBoundsParams"); params.RichText = false
        for _, r in rows do
            local lbl, parent = r.frame:FindFirstChild("Label"), r.frame.Parent
            if lbl and parent and lbl.AbsoluteSize.X >= 1 then
                local w = lbl.AbsoluteSize.X
                local size = math.clamp(math.round(parent.AbsoluteSize.Y * flag(TradingFlags.SignTextSizeRatio, 0.1)), flag(TradingFlags.SignMinTextSize, 8), flag(TradingFlags.SignMaxTextSize, 30))
                params.Font, params.Size, params.Width, params.Text = lbl.FontFace, size, w, r.text
                local ok, b = pcall(TextService.GetTextBoundsAsync, TextService, params); local h = if ok then b.Y else size
                if ok and w < b.X and b.X > 0 then params.Size = math.max(1, math.floor(size * (w / b.X))); local ok2, b2 = pcall(TextService.GetTextBoundsAsync, TextService, params); if ok2 then h = b2.Y end end
                lbl.TextScaled, lbl.TextWrapped, lbl.TextSize = false, true, size
                r.frame.Size = UDim2.new(r.frame.Size.X.Scale, r.frame.Size.X.Offset, 0, math.max(math.round(h + size), math.round(size * 2)))
            end
        end
        params:Destroy(); sf.CanvasPosition = Vector2.new(0, sf.AbsoluteCanvasSize.Y)
    end)
end
local function simChatSend(u, text, preset)
    if Sim.state ~= "open" and Sim.state ~= "processing" then return false end
    text = string.gsub(tostring(text or ""), "[\r\n]", "")
    local maxLen = flag(TradingFlags and TradingFlags.SignMaxLength, 100); if #text > maxLen then text = string.sub(text, 1, maxLen) end
    if text == "" then return false end
    if u == LP.UserId then
        local left = math.ceil(Sim.chatCd - os.clock()); if left > 0 then notifyError(("Please wait %*s before sending another message"):format(left)); return false end
        Sim.chatCd = os.clock() + (if preset then flag(TradingFlags.SignPresetCooldown, 5) else flag(TradingFlags.SignCooldown, 5)); sound("Sounds.Sfx.Activated")
    end
    table.insert(Sim.chat, { u = u, t = text }); simChatRows(); return true
end
local function simChatSetup()
    local gui = tradeGui(); local chat = gui and gui:FindFirstChild("Chat"); if not chat then return end
    if Sim.chatTrove then Sim.chatTrove:Destroy() end
    local tr = Trove.new(); Sim.chatTrove = tr; local mode = Sim.cfg.chat
    local on = mode ~= "off" and (Sim.state == "open" or Sim.state == "processing")
    chat.Visible, chat.NormalChat.Visible, chat.RestrictedChat.Visible = on, on and mode == "free", on and mode == "presets"
    pcall(function() chat.Header.Txt1.Text = "Trade Chat" end); if not on then return end
    if mode == "presets" then
        local presets, btns = flag(TradingFlags.SignPresets, {}), {}
        for _, b in chat.RestrictedChat.Presets:GetChildren() do if b:IsA("GuiButton") then table.insert(btns, b) end end
        table.sort(btns, function(a, b) return a.Name < b.Name end)
        for i, b in btns do
            local txt = presets[i] or ""; local lbl = b:FindFirstChildWhichIsA("TextLabel")
            if lbl then lbl.Text = txt else b.Text = txt end; b.Visible = txt ~= ""
            tr:Add(b.Activated:Connect(function() simChatSend(LP.UserId, txt, true) end))
        end
    else
        local box = chat.NormalChat.ChatBox.TextBox; box.ClearTextOnFocus, box.TextEditable, box.Active, box.Interactable = false, true, true, true
        tr:Add(box:GetPropertyChangedSignal("Text"):Connect(function()
            local v = string.gsub(box.Text, "[\r\n]", ""); local maxLen = flag(TradingFlags.SignMaxLength, 100)
            if utf8.len(v) == nil then v = "" elseif #v > maxLen then v = string.sub(v, 1, maxLen) end
            if box.Text ~= v then box.Text = v end
        end))
        tr:Add(box.Focused:Connect(function() local left = math.ceil(Sim.chatCd - os.clock()); if left > 0 then box:ReleaseFocus(); notifyError(("Please wait %*s before sending another message"):format(left)) end end))
        tr:Add(box.FocusLost:Connect(function(enter) if enter and #box.Text > 0 then local t = box.Text; if simChatSend(LP.UserId, t, false) then box.Text = "" end end end))
    end
    simChatRows()
end

function simRefresh()
    if Sim.state ~= "open" and Sim.state ~= "processing" then return end
    local gui = tradeGui(); if not gui then return end
    local allReady, allAcc, left = simAllReady(), simAllAccepted(), Sim.lastChange + 5 - workspace:GetServerTimeNow()
    local green = left <= 0
    if green then if not allReady then if not simHasOffer() or Sim.me.ready then green = false end elseif Sim.me.accepted then green = false end end
    local other = gui.Other
    pcall(function() Spr.target(other.ReadyButton, 1, 5, { BackgroundColor3 = if not green then Color3.fromRGB(112, 112, 112) else Color3.fromRGB(81, 158, 86) }) end)
    other.Timer.Text = if allAcc or Sim.state == "processing" then "Processing..." elseif left > 0 then ("⏰%*s Left"):format((math.floor(left * 10)) / 10) else ""
    other.ReadyButton.Txt.Text = if not allReady then "READY" else "ACCEPT"
    gui.Your.Ready.Visible, gui.Your.Ready.Label.Text = if not Sim.me.accepted then (if not allReady then Sim.me.ready else false) else true, if not Sim.me.accepted then "Ready!" else "Confirmed!"
    other.Ready.Visible, other.Ready.Label.Text = if not Sim.bot.accepted then (if not allReady then Sim.bot.ready else false) else true, if not Sim.bot.accepted then "Ready!" else "Confirmed!"
    local sb = gui:FindFirstChild("Side Buttons"); if sb then sb.Visible = not allAcc end
    for _, c in Sim.cards do simApplyCard(c) end; simSlots(gui)
    local chat = gui:FindFirstChild("Chat"); if chat and chat.Visible ~= (Sim.cfg.chat ~= "off") then simChatSetup() end
end
local function simSetTab(t)
    if not simTypeActive(t) then return end; Sim.tab = t
    local gui = tradeGui(); local sb = gui and gui:FindFirstChild("Side Buttons")
    for _, b in sb and sb:GetChildren() or {} do if b:IsA("GuiButton") then b.BackgroundColor3 = if SIM_TAB[b.Name] ~= t then Color3.fromRGB(64, 86, 97) else Color3.fromRGB(81, 158, 86) end end
    simRefresh()
end

local simClose
local function simComplete()
    local token = Sim.n; Sim.state = "processing"; simRefresh(); simPush(); task.wait(2 + rtt())
    if Sim.n ~= token or Sim.state ~= "processing" then return end
    local err, why = simSpaceError()
    if why then Sim.state = "open"; simChanged(); simRefresh(); simPush(); simError(err, why); return end
    local gave, got = {}, table.clone(Sim.partner)
    for _, it in Sim.mine do if it.selected and it.fake and Fakes[it.fake.uid] == it.fake then table.insert(gave, it.fake) end end
    local function rec(r) return { Index = r.Index, Mutation = r.Mutation, Traits = r.Traits and table.clone(r.Traits) or nil, OneOfOne = r.OneOfOne == true } end
    local you, other = { brainrots = {}, gears = {}, baseSkins = {} }, { brainrots = {} }
    for _, it in Sim.mine do
        if it.selected then
            if it.type == "Brainrot" then table.insert(you.brainrots, rec(it.record))
            elseif it.type == "Gear" then table.insert(you.gears, { GearName = it.record.GearName })
            else table.insert(you.baseSkins, { SkinName = it.record.SkinName }) end
        end
    end
    for _, p in got do table.insert(other.brainrots, rec({ Index = p.index, Mutation = p.mutation, Traits = cleanTraits(p.traits), OneOfOne = p.oneOfOne })) end
    table.insert(Sim.history, 1, { id = HttpService:GenerateGUID(false), time = math.floor(workspace:GetServerTimeNow()), otherUsername = simName(), otherUserId = simId(), you = you, other = other })
    simClose(true)
    for _, f in gave do try("trade sim out", removeFake, f) end
    for _, p in got do try("trade sim in", spawnFake, { index = p.index, mutation = p.mutation, traits = p.traits, fromTrade = true }) end
    sound("Sounds.Sfx.Activated"); simNotifyLearned("end:complete", simName()); pushList()
    if Sim.renderHistory then try("history", Sim.renderHistory) end
end
local function simBotCan(kind)
    if Sim.state ~= "open" then return false, "Нет открытого трейда" end
    if workspace:GetServerTimeNow() < Sim.lastChange + 5 then return false, "Подождите таймер 5с" end
    if kind == "ready" then
        if Sim.bot.ready then return false, "Он уже готов" end
        if simAllReady() then return false, "Оба уже готовы" end
        if not simHasOffer() then return false, "Трейд пуст" end
    else
        if not simAllReady() then return false, "Оба должны нажать Ready сначала" end
        if Sim.bot.accepted then return false, "Он уже принял" end
    end
    local _, why = simSpaceError(); if why then return false, why end; return true
end
local function simTouch() Sim.lastChange = workspace:GetServerTimeNow() end
local function simBotDo(kind)
    local ok, why = simBotCan(kind); if not ok then bus.evt:Fire("simfail", why); return end
    if kind == "ready" then Sim.bot.ready = true else Sim.bot.accepted = true end
    if not simAllAccepted() then simTouch() end; simRefresh(); simPush()
    if simAllAccepted() then simComplete() end
end
local function simBotFollow(kind)
    local token = Sim.n
    while Sim.n == token and Sim.state == "open" and workspace:GetServerTimeNow() < Sim.lastChange + 5 do task.wait(0.1) end
    task.wait(1 + math.random() * 1.5 + rtt())
    if Sim.n ~= token or Sim.state ~= "open" then return end
    if kind == "ready" and not Sim.me.ready then return end
    if kind == "accept" and not Sim.me.accepted then return end
    if simBotCan(kind) then simBotDo(kind) end
end
local function simReadyClick()
    if Sim.state ~= "open" then return end; sound("Sounds.Sfx.Activated")
    if workspace:GetServerTimeNow() < Sim.lastChange + 5 then return end
    if not simAllReady() and (Sim.me.ready or not simHasOffer()) then return end
    if simAllReady() and Sim.me.accepted then return end
    task.wait(rtt()); if Sim.state ~= "open" then return end
    local err, why = simSpaceError(); if why then simError(err, why); return end
    if simAllReady() then
        Sim.me.accepted = true; if simAllAccepted() then simRefresh(); simPush(); simComplete(); return end
        simTouch(); simRefresh(); simPush()
        if Sim.cfg.botAccept == "auto" then task.spawn(try, "trade sim bot", simBotFollow, "accept") end
    else
        Sim.me.ready = true; simTouch(); simRefresh(); simPush()
        if Sim.cfg.botReady == "auto" and not Sim.bot.ready then task.spawn(try, "trade sim bot", simBotFollow, "ready") end
    end
end
function simClose(done)
    local wasOpen = Sim.state == "open" or Sim.state == "processing"
    Sim.n += 1; Sim.state, Sim.inflight, Sim.acceptInviteFn, bus.simOpen = "idle", false, nil, false
    for _, t in { Sim.trove, Sim.chatTrove, Sim.chatRows } do pcall(function() t:Destroy() end) end
    Sim.trove, Sim.chatTrove, Sim.chatRows = nil, nil, nil
    for _, c in Sim.cards do pcall(function() c.trove:Destroy() end) end
    for _, c in Sim.otherCards do pcall(function() c.trove:Destroy() end) end
    Sim.cards, Sim.otherCards, Sim.mine, Sim.partner, Sim.chat = {}, {}, {}, {}, {}
    if wasOpen then
        pcall(function() InterfaceController:SetState("TradeLiveTrade", false) end)
        local gui = tradeGui(); if gui then gui.Your.Ready.Visible, gui.Other.Ready.Visible = false, false end
    end
    simPush()
end
local function simBusy() if tradeData() or LP:GetAttribute("IsTrading") then bus.evt:Fire("simfail", "Вы уже в настоящем трейде"); return true end; return false end
local function simOpen()
    if Sim.state == "open" or Sim.state == "processing" or simBusy() then return end
    local gui = tradeGui(); if not gui then bus.evt:Fire("simfail", "Окно трейда игры не найдено") return end
    Sim.state, bus.simOpen, Sim.n = "open", true, Sim.n + 1
    Sim.me, Sim.bot = { ready = false, accepted = false }, { ready = false, accepted = false }
    Sim.lastChange, Sim.inflight, Sim.nextChange, Sim.chat, Sim.chatCd = workspace:GetServerTimeNow() - 5, false, 0, {}, 0
    simComputeOther(); Sim.cards, Sim.otherCards, Sim.mine, Sim.trove = {}, {}, {}, Trove.new()
    gui.Other.Username.Text = ("@%*'s Offer"):format(simName())
    gui.Other.PlayerImage.Headshot.Image = ("rbxthumb://type=AvatarHeadShot&id=%*&w=100&h=100"):format(simId())
    gui.Your.Username.Text = "Your Offer"; gui.Your.PlayerImage.Headshot.Image = ("rbxthumb://type=AvatarHeadShot&id=%*&w=100&h=100"):format(LP.UserId)
    for _, n in { "YourSign", "OtherSign" } do local s = gui:FindFirstChild(n); if s then s.Visible = false end end
    gui.Other.ReadyButton.Txt.Text = "READY"
    local sb = gui:FindFirstChild("Side Buttons")
    for _, b in sb and sb:GetChildren() or {} do
        if b:IsA("GuiButton") then local t = SIM_TAB[b.Name]; b.Visible = t ~= nil and simTypeActive(t); if t then Sim.trove:Add(b.Activated:Connect(function() sound("Sounds.Sfx.Activated"); simSetTab(t) end)) end end
    end
    local function cancel() if Sim.state ~= "open" then return end; sound("Sounds.Sfx.Activated"); simClose(false); simNotifyLearned("end:cancel") end
    Sim.trove:Add(gui.Other.Cancel.Activated:Connect(cancel)); Sim.trove:Add(gui.Header.Close.Activated:Connect(cancel))
    Sim.trove:Add(gui.Other.ReadyButton.Activated:Connect(function() task.spawn(try, "trade sim ready", simReadyClick) end))
    pcall(function() InterfaceController:SetState("TradePlayerList", false) end); pcall(function() InterfaceController:SetState("TradeLiveTrade", true) end)
    simRenderMine(); simRenderOther(); simChatSetup(); simSetTab("Brainrot"); simPush()
end
local function simReceiveInvite()
    if Sim.state ~= "idle" or simBusy() then return end
    local tp = PlayerGui:FindFirstChild("TradePrompts"); local tmpl = tp and tp:FindFirstChild("Prompt")
    if not tmpl then bus.evt:Fire("simfail", "Уведомление трейда игры не найдено") return end
    Sim.state, Sim.n = "invite_in", Sim.n + 1; local token = Sim.n
    local fr = tmpl:Clone(); fr.Username.Text, fr.Visible = ("@%* wants to trade with you"):format(simName()), true
    local remove = CornerNotificationController:Add(fr); local busy = false
    local function gone() Sim.acceptInviteFn = nil; pcall(remove); if Sim.n == token and Sim.state == "invite_in" then Sim.state = "idle"; simPush() end end
    local function accept()
        if busy or Sim.n ~= token or Sim.state ~= "invite_in" then return false end
        busy, Sim.acceptInviteFn = true, nil; sound("Sounds.Sfx.Activated"); pcall(remove); task.wait(rtt())
        if Sim.n == token and Sim.state == "invite_in" then Sim.state = "idle"; try("trade sim open", simOpen) end; return true
    end
    Sim.acceptInviteFn = accept; simPush(); fr.Yes.Activated:Connect(accept)
    fr.No.Activated:Connect(function() if not busy then sound("Sounds.Sfx.Activated"); gone() end end); task.delay(30, gone)
end
local function simAcceptInvite() if Sim.state == "invite_in" and Sim.acceptInviteFn then return Sim.acceptInviteFn() end; return false end
local function simSendInvite()
    if Sim.state ~= "idle" or simBusy() then return end; Sim.state, Sim.n = "invite_out", Sim.n + 1; local token = Sim.n
    simPush(); sound("Sounds.Sfx.Activated"); task.wait(rtt()); task.wait(1.5 + math.random() * 2)
    if Sim.n == token and Sim.state == "invite_out" then Sim.state = "idle"; try("trade sim open", simOpen) end
end
local function simAddPartner(sel)
    if Sim.state ~= "open" then bus.evt:Fire("simfail", "Сначала откройте трейд с @Roblox"); return end
    if not (sel and AnimalsData[sel.index]) then return end
    if simAllReady() then bus.evt:Fire("simfail", "Оба готовы: предложение заблокировано"); return end
    if simOfferCount("bot") + 1 > Sim.other.used then bus.evt:Fire("simfail", ("У него на базе только %d брейнрот(ов) (измените его слоты в хабе)"):format(Sim.other.used)); return end
    local y, ymax = simSlotsAfter(); if y + 1 > ymax then bus.evt:Fire("simfail", ("На вашей базе будет %d/%d: предложите своего брейнрота или освободите слот"):format(y + 1, ymax)); return end
    task.wait(rtt()); if Sim.state ~= "open" then return end; Sim.n += 1
    table.insert(Sim.partner, { key = ("P%*%*"):format(Sim.n, string.sub(HttpService:GenerateGUID(false), 1, 4)), index = sel.index, mutation = sel.mutation, traits = type(sel.traits) == "table" and table.clone(sel.traits) or {}, oneOfOne = autoOneOfOne(sel.index, sel.mutation) })
    simChanged(); simRenderOther(); simRefresh(); simPush()
end
local function simRemovePartner(key)
    if Sim.state ~= "open" then return end
    if simAllReady() then bus.evt:Fire("simfail", "Оба готовы: предложение заблокировано"); return end
    task.wait(rtt()); if Sim.state ~= "open" then return end
    for i, p in Sim.partner do if p.key == key then table.remove(Sim.partner, i); simChanged(); simRenderOther(); simRefresh(); simPush(); return end end
end
local function simConfig(cfg)
    if type(cfg) ~= "table" then return end; local prevName = simName()
    for k in Sim.cfg do if cfg[k] ~= nil then Sim.cfg[k] = cfg[k] end end
    if type(Sim.cfg.botName) ~= "string" or Sim.cfg.botName == "" then Sim.cfg.botName = SIM_NAME end
    local nm = simName()
    if nm ~= prevName and nm ~= SIM_NAME and not simIdCache[string.lower(nm)] and not Players:FindFirstChild(nm) then
        task.spawn(function()
            local ok, id = pcall(function() return Players:GetUserIdFromNameAsync(nm) end)
            if ok and type(id) == "number" then
                simIdCache[string.lower(nm)] = id
                if simName() == nm and Sim.state == "open" then
                    local gui = tradeGui(); local img = gui and gui:FindFirstChild("Other") and gui.Other:FindFirstChild("PlayerImage")
                    if img and img:FindFirstChild("Headshot") then img.Headshot.Image = ("rbxthumb://type=AvatarHeadShot&id=%*&w=100&h=100"):format(id) end
                end
            end
        end)
    end
    if Sim.state == "open" or Sim.state == "processing" then
        if nm ~= prevName then
            local gui = tradeGui()
            if gui and gui:FindFirstChild("Other") then
                gui.Other.Username.Text = ("@%*'s Offer"):format(nm)
                local img = gui.Other:FindFirstChild("PlayerImage"); if img and img:FindFirstChild("Headshot") then img.Headshot.Image = ("rbxthumb://type=AvatarHeadShot&id=%*&w=100&h=100"):format(simId()) end
            end
        end
        simChatSetup(); simComputeOther(); simRefresh()
    end
    simPush()
end
bus.onRealTradeEnd = function(partner, lastBrainrot)
    if partner and type(partner.name) == "string" and partner.name ~= "" then
        if type(partner.userId) == "number" then simIdCache[string.lower(partner.name)] = partner.userId end
        if Sim.cfg.autoFillPartner then local clean = string.sub(string.gsub(partner.name, "[^%w_]", ""), 1, 20); if clean ~= "" then Sim.cfg.botName = clean; simPush(); bus.evt:Fire("autoFillPartner", clean) end end
    end
    if Sim.cfg.autoFillOffer and type(lastBrainrot) == "table" and type(lastBrainrot.index) == "string" and AnimalsData[lastBrainrot.index] then bus.evt:Fire("autoFillLastBrainrot", lastBrainrot) end
end
local wasTimerOk = false
local function simTick()
    if Sim.state ~= "open" and Sim.state ~= "processing" then return end
    if tradeData() then simClose(false) return end; simRefresh()
    local ok = Sim.lastChange + 5 - workspace:GetServerTimeNow() <= 0
    if ok ~= wasTimerOk then wasTimerOk = ok; simPush() end
end
local function simTick1()
    if Sim.state ~= "open" then return end
    if Sim.cfg.slotMode == "player" then local before = Sim.other.used; simComputeOther(); if before ~= Sim.other.used then simPush() end end
    simRenderMine(); simRefresh()
end
local UIS = game:GetService("UserInputService")
local Watch = { hooked = setmetatable({}, { __mode = "k" }) }
local function simWatchReal()
    bus.learnNotify = nil; local d, gui = tradeData(), tradeGui(); if not (d and gui) then return end
    local users, players = type(d.users) == "table" and d.users or {}, type(d.players) == "table" and d.players or {}
    for k, uid in users do
        local p = players[k]
        if uid ~= LP.UserId and type(p) == "table" and type(p.maxSlots) == "number" and type(p.emptySlots) == "number" then
            local lr = Sim.lastReal
            if not lr or lr.userId ~= uid or lr.maxSlots ~= p.maxSlots or lr.emptySlots ~= p.emptySlots then
                local pl = Players:GetPlayerByUserId(uid); local uname = pl and pl.Name or tostring(p.username or "?")
                Sim.lastReal = { name = uname, userId = uid, maxSlots = p.maxSlots, emptySlots = p.emptySlots }; simIdCache[string.lower(uname)] = uid; simPush()
            end
        end
    end
    local sf = gui.Your:FindFirstChild("ScrollingFrame")
    for _, f in sf and sf:GetChildren() or {} do
        local t, key = string.match(f.Name, "^Selection_(%a+)_(.+)$"); local sp = f:FindFirstChild("Spacer")
        if t and sp and not Watch.hooked[sp] and string.sub(key, 1, 1) ~= "V" then Watch.hooked[sp] = true; sp.Activated:Connect(function() bus.tradeClickAt = os.clock() end) end
    end
end

local Hist = { rows = {}, closedTmpl = nil, openedTmpl = nil, realTime = {} }
local MONTHS = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }
local function histFrame() local g = PlayerGui:FindFirstChild("TradePlayerList"); local t = g and g:FindFirstChild("TradePlayerList"); local s = t and t:FindFirstChild("Sections"); local h = s and s:FindFirstChild("History"); return h and h:FindFirstChild("ScrollingFrame") end
local function parseTradeTime(txt)
    local mo, d, h, mi, ap = string.match(txt or "", "^(%a+) (%d+), (%d+):(%d+) (%a+)$"); if not mo or not MONTHS[mo] then return nil end
    h = tonumber(h) % 12 + (if ap == "PM" then 12 else 0); local nowT = os.time(); local off = os.time(os.date("*t", nowT)) - nowT; local now = os.date("*t", nowT)
    local function mk(year) return os.time({ year = year, month = MONTHS[mo], day = tonumber(d), hour = h, min = mi, sec = 0 }) - off end
    local t = mk(now.year); if t > nowT + 86400 then t = mk(now.year - 1) end; return t
end
local function rowLabels(btn) local left, right; for _, c in btn:GetChildren() do if c:IsA("TextLabel") then if c.TextXAlignment ~= Enum.TextXAlignment.Right then left = c else right = c end end end; return left, right end
local function histCapture(c)
    if c:GetAttribute("BRSHist") then return end
    if c.Name == "ClosedTemplate" and not Hist.closedTmpl then Hist.closedTmpl = c:Clone(); Hist.closedTmpl:SetAttribute("BRSIdx", nil)
    elseif c.Name == "OpenedTemplate" and not Hist.openedTmpl then
        local o = c:Clone()
        for _, side in { "You", "Other" } do local sc = o:FindFirstChild("Btn") and o.Btn:FindFirstChild(side) and o.Btn[side]:FindFirstChild("ItemsScroll"); for _, x in sc and sc:GetChildren() or {} do if x:IsA("GuiObject") then x:Destroy() end end end
        o:SetAttribute("BRSIdx", nil); Hist.openedTmpl = o
    end
end
local function histFill(scroll, data, tr)
    local tmpl = tradeGui() and tradeGui().Your.ScrollingFrame:FindFirstChild("Template"); if not (scroll and tmpl) then return end
    local grid = scroll:FindFirstChildOfClass("UIGridLayout"); if grid then local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled; grid.CellSize = if not touch then UDim2.new(0.33, -2, 0.75, -2) else UDim2.new(0.5, -2, 0.8, -2) end
    for _, kind in { { "Brainrot", "brainrots" }, { "BaseSkin", "baseSkins" }, { "Gear", "gears" } } do
        for _, r in type(data) == "table" and type(data[kind[2]]) == "table" and data[kind[2]] or {} do local card = tr:Clone(tmpl); card.Visible = true; simRenderCard(card, { type = kind[1], record = r }, tr, "TradeHistory"); card.Parent = scroll end
    end
end
local histLayout
local function histDraw(entry)
    local sf = histFrame(); local row = Hist.rows[entry.id]; if row then pcall(function() row.trove:Destroy() end) end
    if not sf then Hist.rows[entry.id] = nil return end
    local tmpl = if row and row.open and Hist.openedTmpl then Hist.openedTmpl else Hist.closedTmpl; if not tmpl then Hist.rows[entry.id] = nil return end
    local open, tr = tmpl == Hist.openedTmpl, Trove.new(); local f = tr:Clone(tmpl); f:SetAttribute("BRSHist", entry.id); f.Visible = true
    local btn, headshot = f:FindFirstChild("Btn"), "rbxthumb://type=AvatarHeadShot&id=%*&w=100&h=100"
    if btn and not open then
        local l, r = rowLabels(btn); if l then l.Text = ("Trade with @%*"):format(entry.otherUsername or "?") end; if r then r.Text = os.date("%b %d, %I:%M %p", math.floor(entry.time)) end
        pcall(function() btn.PlayerImage.Headshot.Image = headshot:format(entry.otherUserId) end)
    elseif btn then
        pcall(function() btn.You.PlayerImage.Headshot.Image = headshot:format(LP.UserId) end); histFill(btn.You and btn.You:FindFirstChild("ItemsScroll"), entry.you, tr)
        pcall(function() btn.Other.Label.Text = ("@%*"):format(entry.otherUsername or "?") end); pcall(function() btn.Other.PlayerImage.Headshot.Image = headshot:format(entry.otherUserId) end)
        histFill(btn.Other and btn.Other:FindFirstChild("ItemsScroll"), entry.other, tr)
    end
    local r = { inst = f, trove = tr, open = open, entry = entry }; Hist.rows[entry.id] = r
    if btn then
        tr:Add(btn.Activated:Connect(function()
            sound("Sounds.Sfx.Activated")
            if not Hist.openedTmpl and not r.open then bus.evt:Fire("simfail", "Откройте один раз настоящий трейд в истории, чтобы скрипт скопировал открытый вид"); return end
            r.open = not r.open; histDraw(entry); histLayout()
        end))
    end
    f.Parent = sf
end
function histLayout()
    local sf = histFrame(); if not sf then return end; local real = {}
    for _, c in sf:GetChildren() do
        if c:IsA("GuiObject") and not c:GetAttribute("BRSHist") then
            local idx = c:GetAttribute("BRSIdx")
            if idx then local t = Hist.realTime[idx]; local btn = c:FindFirstChild("Btn"); if btn and c.Name == "ClosedTemplate" then local _, r = rowLabels(btn); t = parseTradeTime(r and r.Text) or t; Hist.realTime[idx] = t end; table.insert(real, { inst = c, idx = idx, t = t }) end
        end
    end
    table.sort(real, function(a, b) return a.idx < b.idx end); local ours = {}
    for _, e in Sim.history do local r = Hist.rows[e.id]; if r and r.inst.Parent == sf then table.insert(ours, { inst = r.inst, t = e.time }) end end
    table.sort(ours, function(a, b) return a.t > b.t end); local order, ri = 0, 1
    for _, o in ours do local minute = o.t - o.t % 60; while real[ri] and (real[ri].t or math.huge) > minute do order += 1; real[ri].inst.LayoutOrder = order; ri += 1 end; order += 1; o.inst.LayoutOrder = order end
    while real[ri] do order += 1; real[ri].inst.LayoutOrder = order; ri += 1 end
end
local function histRenderAll()
    local sf = histFrame(); if not sf then return end
    for _, c in sf:GetChildren() do if c:IsA("GuiObject") then histCapture(c) end end; local keep = {}
    for _, e in Sim.history do keep[e.id] = true; local r = Hist.rows[e.id]; if not r or not r.inst.Parent then histDraw(e) end end
    for id, r in Hist.rows do if not keep[id] then pcall(function() r.trove:Destroy() end); Hist.rows[id] = nil end end; histLayout()
end
Sim.renderHistory = histRenderAll
local function histHook()
    local sf = histFrame(); if not sf or Hist.hookedFrame == sf then return end; Hist.hookedFrame = sf
    Global:Add(sf.ChildAdded:Connect(function(c) if not c:IsA("GuiObject") or c:GetAttribute("BRSHist") then return end; c:SetAttribute("BRSIdx", c.LayoutOrder); histCapture(c); task.defer(function() try("history", histRenderAll) end) end))
    for _, c in sf:GetChildren() do if c:IsA("GuiObject") and c:GetAttribute("BRSHist") then c:Destroy() elseif c:IsA("GuiObject") and not c:GetAttribute("BRSIdx") then c:SetAttribute("BRSIdx", c.LayoutOrder) end end
    histRenderAll()
end
local function histTemplatesFromGame()
    if Hist.closedTmpl and Hist.openedTmpl then return end; local sf = histFrame(); if not sf or not bus.histTemplates then return end
    for _, c in sf:GetChildren() do if c:IsA("GuiObject") and not c:GetAttribute("BRSHist") and c:FindFirstChild("Btn") then local ok, closed, opened = pcall(bus.histTemplates, c.Btn); if ok then if closed and not Hist.closedTmpl then Hist.closedTmpl = closed:Clone() end; if opened and not Hist.openedTmpl then histCapture(opened) end end; break end end
end

bus.simSave = function() return { history = Sim.history, lastReal = Sim.lastReal } end
bus.simLoad = function(t)
    if type(t.history) == "table" then local seen = {}; Sim.history = {}; for _, e in t.history do if type(e) == "table" and type(e.id) == "string" and type(e.time) == "number" and not seen[e.id] then seen[e.id] = true; table.insert(Sim.history, e) end end; table.sort(Sim.history, function(a, b) return a.time > b.time end) end
    if type(t.lastReal) == "table" and type(t.lastReal.maxSlots) == "number" then Sim.lastReal = t.lastReal end; histRenderAll(); simPush()
end
bus.simLearned = simLearned
local histAcc = 0
local function simHistTick()
    histHook(); histAcc += 1
    if histAcc >= 10 then
        histAcc = 0; histTemplatesFromGame(); local sf = histFrame()
        if sf then local missing = false; for _, e in Sim.history do local r = Hist.rows[e.id]; if not r or r.inst.Parent ~= sf then missing = true break end end; if missing then histRenderAll() end end
    end
end

SimAPI.receiveInvite, SimAPI.acceptInvite, SimAPI.sendInvite = simReceiveInvite, simAcceptInvite, simSendInvite
SimAPI.addPartner, SimAPI.removePartner = simAddPartner, simRemovePartner
SimAPI.close, SimAPI.tick, SimAPI.tick1 = simClose, simTick, simTick1
SimAPI.botDo, SimAPI.config = simBotDo, simConfig
SimAPI.chatAs = function(text) simChatSend(simId(), text, false) end
SimAPI.state = function() return Sim.state end
SimAPI.notifyLearned = simNotifyLearned
SimAPI.partnerName = simName
SimAPI.watch = function() try("trade real", simWatchReal); try("history", simHistTick) end
SimAPI.clearHistory = function(id) for i, e in Sim.history do if id == nil or e.id == id then table.remove(Sim.history, i); if id then break end end end; if id == nil then Sim.history = {} end; histRenderAll(); simPush() end
SimAPI.shutdown = function() for _, r in Hist.rows do pcall(function() r.trove:Destroy() end) end; Hist.rows = {}; local sf = histFrame(); for _, c in sf and sf:GetChildren() or {} do if c:GetAttribute("BRSHist") then c:Destroy() end end end
SimAPI.debug = function() return Sim end
SimAPI.players = function()
    local list = {}; for _, pl in Players:GetPlayers() do if pl ~= LP then local max, used = simPlayerBase(pl.UserId); if max then table.insert(list, { id = pl.UserId, name = pl.Name, max = max, used = used }) end end end
    bus.simPlayers = list; bus.evt:Fire("simPlayers")
end
end)()

bus.fuseReturn = nil
;(function()
local CS = game:GetService("CollectionService")
local FuseData = req("Datas.FuseMachineData")
local VFX = req("Shared.VFX")
local Gradients = req("Packages.Gradients")
local MutationText = req("Shared.MutationText")
local FUSE_SLOTS = (FuseData and FuseData.FuseSlots) or 4
local TONGUE_BONES = { "Bone.003", "Bone.004", "Bone.005", "Bone.006" }
local Fuse = { hooked = setmetatable({}, { __mode = "k" }), rows = {}, labels = {}, busy = false }

local function machine() return CS:GetTagged("FuseMachine")[1] end
local function fakesInFuse() local list = {}; for _, f in Fakes do if f.fuse then table.insert(list, f) end end; table.sort(list, function(a, b) return (a.fuseAt or 0) < (b.fuseAt or 0) end); return list end
local function realInFuse() local plot, n = getPlot(), 0; for _, e in plot and realList(plot) or {} do if type(e) == "table" and e.Machine and e.Machine.Type == "Fuse" then n += 1 end end; return n end
local function fuseRunning() local ok, st = pcall(function() return bus.chan and bus.chan:Get("FuseMachine.StartTime") end); return ok and st and st ~= 0 end
local function hauntedRig() for _, rig in CS:GetTagged("HauntedFuseRig") do local p = rig.Parent; if p and not p:GetAttribute("Hidden") then return rig end end; return nil end
local function rotationBetween(a, b)
    local axis, d = a:Cross(b), math.clamp(a:Dot(b), -1, 1); if axis.Magnitude >= 1e-05 then return CFrame.fromAxisAngle(axis.Unit, math.acos(d)) end
    if d > 0 then return CFrame.identity end; local o = a:Cross(Vector3.new(1, 0, 0)); if o.Magnitude < 0.001 then o = a:Cross(Vector3.new(0, 0, 1)) end; return CFrame.fromAxisAngle(o.Unit, math.pi)
end
local function grabWithTongue(model)
    local rig = hauntedRig(); local root = rig and rig:FindFirstChild("RootPart"); local bones = {}
    if root then for _, n in TONGUE_BONES do local b = root:FindFirstChild(n, true); if b and b:IsA("Bone") then table.insert(bones, b) end end end
    if not root or #bones ~= #TONGUE_BONES then model:Destroy() return end
    local rest, cf = table.create(#bones), root.CFrame; for _, b in bones do cf = cf * b.CFrame; table.insert(rest, cf) end
    local along, total = table.create(#bones, 0), 0; for i = 2, #bones do total += (rest[i].Position - rest[i - 1].Position).Magnitude; along[i] = total end; for i, v in along do along[i] = v / total end
    local base = rest[1].Position; local dir = (rest[2].Position - base).Unit; local right = root.CFrame.RightVector; local mouth = base + dir * (total * 0.5)
    local bb, size = model:GetBoundingBox(); local center = bb.Position; local wrapR = math.clamp(math.min(size.X, size.Z) * 0.4, 1, 3)
    local toward = (center - base).Unit; local side = (right - toward * right:Dot(toward)).Unit; local up = side:Cross(toward); if up.Y < 0 then up = -up end
    local tip, pivot = center + side * wrapR, model:GetPivot(); local pivotOff, scale, pts, t0 = pivot.Position - center, model:GetScale(), table.create(#bones), os.clock()
    local conn; conn = RunService.PreSimulation:Connect(function()
        local t = os.clock() - t0; if t >= 0.68 or not root.Parent then conn:Disconnect(); model:Destroy(); return end
        local target, grip, pull, shrink = tip, 1, center, 1
        if t < 0.18 then target = mouth:Lerp(tip, TweenService:GetValue(t / 0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)); grip = 0
        elseif t < 0.3 then grip = TweenService:GetValue((t - 0.18) / 0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        elseif t >= 0.36 then local k = (t - 0.36) / 0.32; pull = center:Lerp(mouth, TweenService:GetValue(k, Enum.EasingStyle.Quad, Enum.EasingDirection.In)); shrink = 1 - 0.75 * k end
        if t >= 0.36 then model:ScaleTo(scale * shrink); model:PivotTo(CFrame.new(pull + pivotOff * shrink) * pivot.Rotation) end
        local r, ang, dist = wrapR * shrink, grip * 3.839724354387525, (target - base).Magnitude; local ctrl = base + dir * (dist * 0.5) + right * (dist * 0.2)
        for i, a in along do
            local u = 1 - a; local onCurve = base * (u * u) + ctrl * (u * 2 * a) + target * (a * a)
            if i == 1 then pts[i] = onCurve elseif grip ~= 0 then local th = ang * (i - 2) / (#bones - 2); local wrap = pull + (side * math.cos(th) + toward * math.sin(th)) * r; pts[i] = if i ~= #bones then onCurve:Lerp(wrap, grip) else wrap else pts[i] = onCurve end
        end
        local endDir, curl, blend, acc = (target - ctrl).Unit, toward * math.cos(ang) - side * math.sin(ang), math.clamp(math.min(t, 0.68 - t) / 0.08, 0, 1), root.CFrame
        for k, b in bones do
            local dirK = if k < #bones then pts[k + 1] - pts[k] else endDir:Lerp(curl, grip); if dirK.Magnitude < 0.0001 then dirK = rest[k].UpVector end; dirK = dirK.Unit
            local rot = rotationBetween(rest[k].UpVector, dirK) * rest[k].Rotation; local roll, proj = -1.0995574287564276, up - dirK * up:Dot(dirK)
            if grip > 0 and proj.Magnitude > 0.001 then local rv = rot.RightVector; roll += (math.atan2(rv:Cross(proj.Unit):Dot(dirK), rv:Dot(proj.Unit)) - roll) * grip end
            local want = CFrame.new(pts[k]) * CFrame.fromAxisAngle(dirK, roll) * rot; local parentCf = acc * b.CFrame; b.Transform = b.Transform:Lerp(parentCf:Inverse() * want, blend); acc = parentCf * b.Transform
        end
    end)
end

local Msg = { recent = {}, lastNames = nil, pending = nil, selfUntil = 0, deposit = nil, ret = nil, hooked = false }
local function msgCheck()
    local p = Msg.pending; if not p then return end; local lname = string.lower(p.name)
    for _, n in Msg.recent do if math.abs(n.t - p.t) <= 3 then local s, e = string.find(string.lower(n.text), lname, 1, true); if s then Msg[p.kind] = { msg = string.sub(n.text, 1, s - 1) .. "{name}" .. string.sub(n.text, e + 1), ok = n.ok }; Msg.pending = nil; return end end end
    if os.clock() - p.t > 3 then local near = {}; for _, n in Msg.recent do if math.abs(n.t - p.t) <= 3 then table.insert(near, n) end end; if #near == 1 then Msg[p.kind] = { msg = near[1].text, ok = near[1].ok } end; Msg.pending = nil end
end
local function msgHook()
    if Msg.hooked then return end; local ng = PlayerGui:FindFirstChild("Notification"); local fr = ng and ng:FindFirstChild("Notification"); if not fr then return end; Msg.hooked = true
    Global:Add(fr.ChildAdded:Connect(function(c)
        if not c:IsA("TextLabel") then return end
        task.defer(function() local raw = c.Text; if raw == "" or os.clock() < Msg.selfUntil then return end; local txt = string.gsub(string.gsub(raw, "<[^>]->", ""), "^%s+", ""); table.insert(Msg.recent, { t = os.clock(), text = txt, ok = string.find(raw, "FA0103", 1, true) == nil }); if #Msg.recent > 12 then table.remove(Msg.recent, 1) end; msgCheck() end)
    end))
end
local function msgWatch()
    msgHook(); local plot = getPlot(); if not plot then return end; local names = {}
    for i, e in realList(plot) do if type(e) == "table" and e.Machine and e.Machine.Type == "Fuse" then names[i] = e.Index end end
    local last = Msg.lastNames; Msg.lastNames = names
    if last then for i, idx in names do if last[i] ~= idx then Msg.pending = { kind = "deposit", name = SA:GetDisplayName(idx) or idx, t = os.clock() } end end; for i, idx in last do if names[i] ~= idx then Msg.pending = { kind = "ret", name = SA:GetDisplayName(idx) or idx, t = os.clock() } end end end
    msgCheck()
end
local function msgShow(kind, f) local m = Msg[kind]; if not m then return end; local name = SA:GetDisplayName(f.index) or f.index; local text = string.gsub(m.msg, "{name}", function() return name end); Msg.selfUntil = os.clock() + 0.5; if m.ok then notifyOk(text) else notifyError(text) end end

local refreshGui
local function deposit(hitbox)
    local c = Carry; if not c or Fuse.busy then return end; local f = c.fake; if not f or Fakes[f.uid] ~= f then return end
    if realInFuse() + #fakesInFuse() >= FUSE_SLOTS or fuseRunning() then return end; Fuse.busy = true
    local snap, idlePos
    if c.model and hauntedRig() then
        snap = c.model:Clone(); for _, g in snap:GetDescendants() do if g:IsA("BillboardGui") then g:Destroy() end end
        local an = c.model:FindFirstChild("AnimationController"); an = an and an:FindFirstChildOfClass("Animator"); for _, tk in an and an:GetPlayingAnimationTracks() or {} do idlePos = tk.TimePosition end
    end
    endCarry(); f.fuse, f.fuseAt, f.stolen = true, workspace:GetServerTimeNow(), false; if f.updateVisibility then f.updateVisibility() end
    pcall(function() SoundController:PlaySound(RS.Sounds.Sfx["Fuse Machine"].Deposit) end); msgShow("deposit", f)
    local m = machine(); pcall(function() VFX.emit(m.Vfx.emitfuse) end)
    local rig = hauntedRig(); local ac = rig and rig:FindFirstChild("AnimationController"); local animator = ac and ac:FindFirstChildOfClass("Animator")
    if animator then pcall(function() local tk = animator:LoadAnimation(RS.Animations.FuseMachine.HauntedInsert); tk.Looped = false; tk:Play(0.1); tk.Stopped:Once(function() tk:Destroy() end) end) end
    if snap then
        snap.Parent = workspace; local an = snap:FindFirstChild("AnimationController"); an = an and an:FindFirstChildOfClass("Animator")
        local idle = AnimAnimals and AnimAnimals:FindFirstChild(f.index); idle = idle and idle:FindFirstChild("Idle")
        if an and idle then local tk = an:LoadAnimation(idle); tk.Looped = true; tk:Play(0); if idlePos and tk.Length > 0 then tk.TimePosition = idlePos % tk.Length end end
        task.delay(0.1, function() try("fuse tongue", grabWithTongue, snap) end)
    end
    updatePrompts(); pushList(); refreshGui(); Fuse.busy = false
end
local function returnFromFuse(f) if not f or Fakes[f.uid] ~= f or not f.fuse then return end; f.fuse, f.fuseAt = nil, nil; if f.updateVisibility then f.updateVisibility() end; sound("Sounds.Sfx.Activated"); msgShow("ret", f); updatePrompts(); pushList(); refreshGui() end
bus.fuseReturn = returnFromFuse
local function guiList() local g = PlayerGui:FindFirstChild("FuseMachine"); local fm = g and g:FindFirstChild("FuseMachine"); return fm and fm:FindFirstChild("Brainrots") end
function refreshGui()
    local box = guiList(); local tmpl = box and box:FindFirstChild("Template"); if not tmpl then return end
    local fakes, empties = fakesInFuse(), {}; for _, c in box:GetChildren() do if c:IsA("GuiObject") and string.match(c.Name, "^Empty%.%d+$") then table.insert(empties, c) end end
    table.sort(empties, function(a, b) return a.LayoutOrder < b.LayoutOrder end); local keep = {}
    for i, f in fakes do
        local slotFrame = empties[i]; keep[f.uid] = true; local row = Fuse.rows[f.uid]
        if not row or not row.frame.Parent then
            if row then pcall(function() row.trove:Destroy() end) end
            local tr, fr = Trove.new(), nil; fr = tr:Clone(tmpl); local def = AnimalsData[f.index]; local rar = def and RaritiesData[def.Rarity]
            fr.Name, fr.BrainrotName.Text, fr.Rarity.Text, fr.Visible, fr.Parent = ("BRSFuse.%*"):format(f.uid), SA:GetDisplayName(f.index), def and def.Rarity or "", true, box
            if f.mutation then pcall(function() MutationText.apply(fr.Mutation, f.mutation, "Auto") end) end
            if rar and rar.GradientPreset then fr.Rarity.TextColor3 = Color3.new(1,1,1); pcall(function() Gradients.apply(fr.Rarity, rar.GradientPreset) end) elseif rar then fr.Rarity.TextColor3 = rar.Color end
            local ok, ab = pcall(function() return AnimatedButton.new(fr.Return) end)
            if ok and ab then tr:Add(ab); pcall(function() ab:Animate() end); tr:Add(ab.OnActivated:Connect(function() try("fuse return", returnFromFuse, f) end))
            else tr:Add(fr.Return.Activated:Connect(function() try("fuse return", returnFromFuse, f) end)) end
            local okV, clean = pcall(function() return SA:AttachOnViewport(f.index, fr.ViewportFrame, true, f.mutation) end); if okV and clean then tr:Add(clean) end
            row = { frame = fr, trove = tr }; Fuse.rows[f.uid] = row
        end
        if slotFrame then row.frame.LayoutOrder = slotFrame.LayoutOrder; if slotFrame.Visible then slotFrame.Visible = false end else row.frame.LayoutOrder = 100 + i end
    end
    for uid, row in Fuse.rows do if not keep[uid] then pcall(function() row.trove:Destroy() end); Fuse.rows[uid] = nil end end
    for i = #fakes + 1, #empties do if not empties[i].Visible then empties[i].Visible = true end end
end
local function hookCounter(lbl)
    if Fuse.labels[lbl] then return end; local st = { mine = nil }; Fuse.labels[lbl] = st
    local function apply() local a, b = string.match(lbl.Text, "^(%d+)/(%d+)$"); if not a or lbl.Text == st.mine then return end; local n = #fakesInFuse(); if n == 0 then return end; st.mine = ("%*/%*"):format(math.min(tonumber(a) + n, tonumber(b)), b); lbl.Text = st.mine end
    st.apply = apply; Global:Add(lbl:GetPropertyChangedSignal("Text"):Connect(apply)); apply()
end

local Odds = { samples = {}, shownKey = nil, hidden = false }
local function recKey(idx, mut, traits) local t = type(traits) == "table" and table.clone(traits) or {}; table.sort(t); return ("%s|%s|%s"):format(tostring(idx), tostring(mut or "None"), table.concat(t, ",")) end
local function comboKey(list) table.sort(list); return table.concat(list, ";") end
local function realRecords() local plot, out = getPlot(), {}; for _, e in plot and realList(plot) or {} do if type(e) == "table" and e.Machine and e.Machine.Type == "Fuse" then table.insert(out, recKey(e.Index, e.Mutation, e.Traits)) end end; return out end
local function chanGet(path) local ok, v = pcall(function() return bus.chan and bus.chan:Get(path) end); return ok and v or nil end
local function cloneOdds(t) if type(t) ~= "table" then return nil end; local o = {}; for k, v in t do if type(k) == "string" and type(v) == "number" then o[k] = v end end; return o end
local function recordReal()
    local recs = realRecords(); if #recs == 0 then return end; local rar = cloneOdds(chanGet("FuseMachine.OutputRarityOdds")); if not rar or next(rar) == nil then return end
    local key = comboKey(recs); local s = { rarity = rar, traits = cloneOdds(chanGet("FuseMachine.OutputTraitsOdds")) or {}, mutation = cloneOdds(chanGet("FuseMachine.OutputMutationOdds")) or {}, cost = chanGet("FuseMachine.Cost"), at = os.time() }
    local old = Odds.samples[key]; if not old or HttpService:JSONEncode(old.rarity) ~= HttpService:JSONEncode(rar) or HttpService:JSONEncode(old.traits) ~= HttpService:JSONEncode(s.traits) then Odds.samples[key] = s end
end
local function fmtPct(v) local _, frac = math.modf(v); return (if frac ~= 0 then "%.2f" else "%d"):format(v) .. "%" end
local function renderOdds(s)
    local g = PlayerGui:FindFirstChild("FuseMachine"); local fm = g and g:FindFirstChild("FuseMachine"); if not fm then return end
    local Fusions, FusionsOld, Lists = fm.Fusions, fm.FusionsOld, fm.Lists
    for _, c in Fusions:GetChildren() do if c:IsA("Frame") and c.Name ~= "Template" then c:Destroy() end end
    for _, c in FusionsOld:GetChildren() do if c:IsA("TextLabel") and c.Name ~= "Template" then c:Destroy() end end
    for _, c in Lists.Mutations.ScrollingFrame:GetChildren() do if c:IsA("Frame") and c.Name ~= "Template" then c:Destroy() end end
    for _, c in Lists.Traits.ScrollingFrame:GetChildren() do if c:IsA("Frame") and c.Name ~= "Template" then c:Destroy() end end
    local anyMut = false
    for key, v in s.mutation do local d = MutationsData[key]; if d then local fr = Lists.Mutations.ScrollingFrame.Template:Clone(); fr.Name, fr.LayoutOrder, fr.Vector.Image, fr.Chance.Text, fr.Visible = key, -v, d.Icon or "", fmtPct(v), true; pcall(function() MutationText.apply(fr.Title, key, "Auto") end); fr:SetAttribute("BRSOdds", true); fr.Parent = Lists.Mutations.ScrollingFrame; anyMut = true end end
    Lists.Mutations.Visible = anyMut; local anyTrait = false
    for key, v in s.traits do local d = TraitsData[key]; if d then local fr = Lists.Traits.ScrollingFrame.Template:Clone(); fr.Name, fr.LayoutOrder, fr.Vector.Image, fr.Title.Text, fr.Title.TextColor3, fr.Title.RichText, fr.Chance.Text, fr.Visible = key, -v, d.Icon or "", d.DisplayWithRichText or d.Display or key, d.Color or Color3.new(1,1,1), true, fmtPct(v), true; fr:SetAttribute("BRSOdds", true); fr.Parent = Lists.Traits.ScrollingFrame; anyTrait = true end end
    Lists.Traits.Visible = anyTrait; local old = false
    for key, v in s.rarity do
        if v ~= 0 then
            local r = RaritiesData[key]
            if r then
                old = true; local lb = FusionsOld.Template:Clone(); lb.Name, lb.Text, lb.LayoutOrder, lb.Visible = key, ("%* (%*)"):format(key, fmtPct(v)), -v, true
                if r.GradientPreset then lb.TextColor3 = Color3.new(1,1,1); pcall(function() Gradients.apply(lb, r.GradientPreset) end) else lb.TextColor3 = r.Color end
                lb:SetAttribute("BRSOdds", true); lb.Parent = FusionsOld
            elseif AnimalsData[key] then
                local def = AnimalsData[key]; local rr = RaritiesData[def.Rarity]; local fr = Fusions.Template:Clone()
                fr.Name, fr.BrainrotName.Text, fr.Weight.Text, fr.LayoutOrder, fr.Visible = ("%*.%*"):format(key, def.Rarity), SA:GetDisplayName(key), fmtPct(v), -v, true
                if rr and rr.GradientPreset then fr.Weight.TextColor3 = Color3.new(1,1,1); pcall(function() Gradients.apply(fr.Weight, rr.GradientPreset) end) elseif rr then fr.Weight.TextColor3 = rr.Color end
                fr:SetAttribute("BRSOdds", true); fr.Parent = Fusions; pcall(function() SA:AttachOnViewport(key, fr.ViewportFrame, true, nil) end)
            end
        end
    end
    Fusions.Visible, FusionsOld.Visible, fm.PossibleFusions.Visible = not old, old, true
end
local function restoreReal(fm)
    local had = false; for _, box in { fm.Fusions, fm.FusionsOld, fm.Lists.Mutations.ScrollingFrame, fm.Lists.Traits.ScrollingFrame } do for _, c in box:GetChildren() do if c:GetAttribute("BRSOdds") then had = true; c:Destroy() end end end
    if not had and not Odds.hidden then return end; Odds.hidden = false
    local rar = cloneOdds(chanGet("FuseMachine.OutputRarityOdds"))
    if rar and next(rar) then renderOdds({ rarity = rar, traits = cloneOdds(chanGet("FuseMachine.OutputTraitsOdds")) or {}, mutation = cloneOdds(chanGet("FuseMachine.OutputMutationOdds")) or {} })
    else fm.Fusions.Visible, fm.FusionsOld.Visible, fm.PossibleFusions.Visible = false, false, false end
end
local function oddsTick()
    local fakes = fakesInFuse()
    if #fakes == 0 then recordReal(); if Odds.shownKey or Odds.hidden then local g = PlayerGui:FindFirstChild("FuseMachine"); local fm = g and g:FindFirstChild("FuseMachine"); if fm then restoreReal(fm) end end; Odds.shownKey = nil; return end
    local recs = realRecords(); for _, f in fakes do table.insert(recs, recKey(f.index, f.mutation, f.traits)) end
    local key, s = comboKey(recs), Odds.samples[comboKey(recs)]
    local g = PlayerGui:FindFirstChild("FuseMachine"); local fm = g and g:FindFirstChild("FuseMachine"); if not fm then return end
    local ours = false; for _, c in fm.Fusions:GetChildren() do if c:GetAttribute("BRSOdds") then ours = true break end end; if not ours then for _, c in fm.FusionsOld:GetChildren() do if c:GetAttribute("BRSOdds") then ours = true break end end end
    if s then if Odds.shownKey ~= key or not ours then Odds.shownKey = key; renderOdds(s) end
    else
        if Odds.shownKey then for _, box in { fm.Fusions, fm.FusionsOld, fm.Lists.Mutations.ScrollingFrame, fm.Lists.Traits.ScrollingFrame } do for _, c in box:GetChildren() do if c:GetAttribute("BRSOdds") then c:Destroy() end end end end
        Odds.shownKey, Odds.hidden = nil, true
        if fm.PossibleFusions.Visible then fm.PossibleFusions.Visible, fm.Fusions.Visible, fm.FusionsOld.Visible, fm.Lists.Mutations.Visible, fm.Lists.Traits.Visible = false, false, false, false, false end
    end
end
bus.fuseSave = function() return { samples = Odds.samples, deposit = Msg.deposit, ret = Msg.ret } end
bus.fuseLoad = function(t) if type(t) ~= "table" then return end; for _, k in { "deposit", "ret" } do if type(t[k]) == "table" and type(t[k].msg) == "string" then Msg[k] = t[k] end end; if type(t.samples) == "table" then for k, v in t.samples do if type(k) == "string" and type(v) == "table" and type(v.rarity) == "table" then Odds.samples[k] = v end end end end
local function tick()
    local m = machine()
    if m and m:FindFirstChild("Hitboxes") then for _, hb in m.Hitboxes:GetChildren() do if hb:IsA("BasePart") and not Fuse.hooked[hb] then Fuse.hooked[hb] = true; Global:Add(hb.Touched:Connect(function(hit) if hit.Name == "HumanoidRootPart" and Carry and Players:GetPlayerFromCharacter(hit.Parent) == LP then try("fuse deposit", deposit, hb) end end)) end end end
    for _, lbl in CS:GetTagged("FuseMachineCountdown") do if lbl:IsA("TextLabel") then hookCounter(lbl); Fuse.labels[lbl].apply() end end
    refreshGui(); oddsTick(); msgWatch()
end
bus.fuseTick = function() try("fuse", tick) end
bus.fuseShutdown = function() for _, row in Fuse.rows do pcall(function() row.trove:Destroy() end) end; Fuse.rows = {}; local box = guiList(); for _, c in box and box:GetChildren() or {} do if c:IsA("GuiObject") and string.match(c.Name, "^Empty%.%d+$") then c.Visible = true end end end
end)()

local function shutdown()
    bus.dead = true; endCarry(); for _, f in Fakes do unrender(f) end; table.clear(Fakes); table.clear(SlotFake); clearAllCards()
    pcall(SimAPI.close, false); pcall(SimAPI.shutdown); if bus.fuseShutdown then pcall(bus.fuseShutdown) end
    for pp, o in bus.swapPatched or {} do pcall(function() local st = pp:GetAttribute("State"); if st == "Grab" and pp.ActionText == "Place" then pp.ActionText = o.text end; if st == "Grab" or st == "Sell" then pp.Enabled = true end end) end
    bus.swapPatched = nil; for i, pair in TempPlace do for _, p in pair do killPrompt(p) end; TempPlace[i] = nil end
    if Trade.blocker then pcall(function() Trade.blocker:Destroy() end) end
    Money.offset, Money.dirty = 0, true; pcall(refreshMoney); pcall(function() Global:Destroy() end)
end

Global:Add(bus.cmd.Event:Connect(function(name, data)
    if bus.dead then return end
    if name == "preview" then task.spawn(try, "preview", buildPreview, data)
    elseif name == "spawn" then task.spawn(function() local before = {}; for uid in Fakes do before[uid] = true end; if not try("spawn", spawnFake, data) then for uid, f in Fakes do if not before[uid] then try("undo", removeFake, f) end end; bus.evt:Fire("spawnfail", "Ошибка (см. BrainrotSpawner/log.txt)") end end)
    elseif name == "grab" then task.spawn(try, "grab", function() local f = Fakes[data]; if f and not f.fuse and not Carry then startCarry(f) end end)
    elseif name == "delete" then task.spawn(try, "delete", deleteFake, data)
    elseif name == "deleteAll" then task.spawn(try, "deleteAll", deleteAll)
    elseif name == "restore" then task.spawn(function() try("restore", restoreState, data); bus.restoreDone = true end)
    elseif name == "simReceiveInvite" then task.spawn(try, "simReceiveInvite", SimAPI.receiveInvite)
    elseif name == "simAcceptInvite" then task.spawn(try, "simAcceptInvite", SimAPI.acceptInvite)
    elseif name == "simSendInvite" then task.spawn(try, "simSendInvite", SimAPI.sendInvite)
    elseif name == "simAddPartner" then task.spawn(try, "simAddPartner", SimAPI.addPartner, data)
    elseif name == "simRemovePartner" then task.spawn(try, "simRemovePartner", SimAPI.removePartner, data)
    elseif name == "simBot" then task.spawn(try, "simBot", SimAPI.botDo, data)
    elseif name == "simConfig" then task.spawn(try, "simConfig", SimAPI.config, data)
    elseif name == "simChatAs" then task.spawn(try, "simChatAs", SimAPI.chatAs, data)
    elseif name == "simPlayers" then task.spawn(try, "simPlayers", SimAPI.players)
    elseif name == "simClearHistory" then task.spawn(try, "simClearHistory", SimAPI.clearHistory, data)
    elseif name == "simCancel" then task.spawn(try, "simCancel", function() local was = SimAPI.state(); if was ~= "open" and was ~= "processing" and was ~= "invite_in" then return end; task.wait(rtt()); if SimAPI.state() ~= was then return end; SimAPI.close(false); if was ~= "invite_in" then SimAPI.notifyLearned("end:cancel", SimAPI.partnerName()) end end)
    elseif name == "hubVisible" then bus.hubVisible = data == true; try("settings btn", SettingsUI.ensureRow)
    elseif name == "resetMoney" then task.spawn(try, "resetMoney", function() local d = -Money.offset; Money.offset, Money.dirty = 0, true; refreshMoney(); bus.money = 0; if d ~= 0 then cashoutPopup(d) end end)
    elseif name == "set1of1" then task.spawn(try, "set1of1", function() local f = data and Fakes[data.uid]; if not f then return end; f.forceOne = if data.mode == "on" then true elseif data.mode == "off" then false else nil; refreshOneOfOne(f); pushList() end)
    elseif name == "shutdown" then try("shutdown", shutdown) end
end))

local acc1, acc01 = 0, 0
Global:Add(RunService.Heartbeat:Connect(function(dt)
    if bus.dead then return end; acc1 += dt; acc01 += dt
    if acc01 >= 0.1 then acc01 = 0; try("trade", syncTrade); try("trade sim", SimAPI.tick); SimAPI.watch(); if bus.fuseTick then bus.fuseTick() end end
    if acc1 >= 1 then
        acc1 = 0
        try("tick", function()
            local plot = getPlot(); local list = plot and realList(plot) or {}
            for _, f in Fakes do
                if plot then
                    local rg, e = bus.realGrab, list[f.slot]; local taken = type(e) == "table" and e.Steal ~= LP.UserId
                    if taken and not f.stolen and rg and os.clock() - rg.at < 3 and rg.slot ~= f.slot and isSlotFree(plot, rg.slot, list) then bus.realGrab = nil; moveFake(f, rg.slot); pushList()
                    elseif taken and not f.stolen then local free = findFreeSlot(plot); if free then moveFake(f, free) else removeFake(f) end; pushList()
                    elseif f.model and f.model.Parent == nil and f.trove then unrender(f); render(f)
                    elseif f.model and f.spawnPart and f.spawnPart.Parent then local pv = f.spawnPart:GetPivot(); if (f.model:GetPivot().Position - pv.Position).Magnitude > 0.05 then f.model:PivotTo(pv) end end
                end
                if f.updateOverhead then f.updateOverhead() end; if f.updateClaim then f.updateClaim() end
            end
            local changed = false
            for _, f in Fakes do if refreshOneOfOne(f) then changed = true end; local ex = bus.existCount and bus.existCount(f.index, f.mutation) or nil; if ex ~= f.lastExist then f.lastExist = ex; changed = true end end
            if changed then pushList() end; updatePrompts(); if Money.offset ~= 0 then hookMoney(); refreshMoney() end; SettingsUI.ensureRow(); SimAPI.tick1(); buildState()
        end)
    end
end))
Global:Add(LP:GetAttributeChangedSignal("IsTrading"):Connect(function() try("prompts", updatePrompts) end))
Global:Add(LP:GetAttributeChangedSignal("Stealing"):Connect(function() try("prompts", updatePrompts) end))
Global:Add(LP:GetAttributeChangedSignal("IsDuelSelecting"):Connect(function() try("prompts", updatePrompts) end))

bus.fakesList = {}; if bus.hubVisible == nil then bus.hubVisible = true end; try("settings btn", SettingsUI.ensureRow); bus.ready = true; bus.evt:Fire("ready")
log("engine ready (" .. #bus.catalog.animals .. " brainrots, " .. #bus.catalog.mutations .. " mutations, " .. #bus.catalog.traits .. " traits)")
]=]

local v = getrenv and getrenv()
if not (v and (setfenv and loadstring)) then warn("[GranpaHUB] executor missing getrenv/setfenv/loadstring"); return end

local function fn()
  local v2, v3 = pcall(require, (ReplicatedStorage:WaitForChild("Controllers")):WaitForChild("DataController"))
  local debugFn = debug and debug.getupvalues or getupvalues
  if not (v2 and (type(v3) == "table" and (type(v3.Load) == "function" and debugFn))) then return nil end
  local v4, v5 = pcall(require, (ReplicatedStorage:WaitForChild("Packages")):WaitForChild("Synchronizer"))
  for _, value in debugFn(v3.Load) do
    if type(value) == "table" and (not (v4 and rawequal(value, v5)) and (rawget(value, "CacheTable") ~= nil and rawget(value, "Listeners") ~= nil)) then return value end
  end
  return nil
end

local bus = { logs = {}, cmd = Instance.new("BindableEvent"), evt = Instance.new("BindableEvent"), chan = fn(), previewWant = 0 }
if not bus.chan then
  task.spawn(function() for _ = 1, 120 do task.wait(1); local v2 = fn(); if v2 then bus.chan = v2; return end end end)
end

local function fn2()
  local debugFn = debug and debug.getupvalues or getupvalues
  local v2, v3 = pcall(require, (ReplicatedStorage:WaitForChild("Controllers")):WaitForChild("IndexController"))
  if not (v2 and (type(v3) == "table" and (type(v3.Start) == "function" and debugFn))) then return nil end
  local v4, v5 = pcall(debugFn, v3.Start)
  for _, value in v4 and v5 or {} do
    if type(value) == "function" then local v6, v7 = pcall(debug.info, value, "n"); if v6 and v7 == "Setup" then return value end end
  end
  return nil
end
bus.indexSetup = fn2()

local function fn3()
  local __BRAntiKick = env.__BRAntiKick or { blocked = 0, watchUntil = 0 }
  env.__BRAntiKick = __BRAntiKick
  __BRAntiKick.core, __BRAntiKick.bus, __BRAntiKick.watchUntil, __BRAntiKick.existStarter = bus, nil, 0, nil
  if type(bus.indexSetup) == "function" and getfenv and setfenv and loadstring then
    pcall(function() local v2 = loadstring("local f = ... ; setfenv(0, getfenv(f)) ; f()", "=ReplicatedStorage.Controllers.IndexController"); setfenv(v2, getfenv(bus.indexSetup)); __BRAntiKick.existStarter = v2 end)
  end
  local checkcallerFn = checkcaller and function() return not checkcaller() end or function() return false end
  local data = { ["c85a2323-36b2-4121-968a-c064a6168aff"] = "AddBrainrot", ["4677f337-8006-49ac-b68d-9cd485140425"] = "RemoveBrainrot", ["6786cce9-00d8-41e9-8beb-d96e0412b78b"] = "AddItem", ["a76f153f-d0cd-4fe4-ba26-a2755f3ec266"] = "RemoveItem", ["23f15b0b-b633-4f6b-888f-5924b7425522"] = "Ready", ["86eea964-f19e-4ac6-b401-a71ecc89e596"] = "Accept", ["171b5ced-5729-49c0-8d80-9c1897ff1ea3"] = "CancelTrade", ["a3b27b3c-4b9b-4a41-af45-7eea6cb59d86"] = "SendChatMessage" }
  local function fn4(arg1) local core = __BRAntiKick.core; return core ~= nil and core.simOpen == true and type(arg1) == "string" and data[arg1] or nil end
  local v2 = utf8.char(65279)
  local function fn6(...)
    for i = 1, select("#", ...) do local v4 = select(i, ...); if (type(v4) == "string" and (string.sub(v4, 1, 3) == "LTO" or string.find(v4, v2, 1, true))) or (type(v4) == "number" and v4 ~= v4) then return true end end
    return false
  end
  local newcclosureFn = newcclosure or function(arg1) return arg1 end
  function __BRAntiKick.nc(arg1, arg2, ...)
    local core = __BRAntiKick.core
    if core and core.wantExist and __BRAntiKick.existStarter and checkcallerFn() then core.wantExist = false; task.spawn(__BRAntiKick.existStarter, core.indexSetup) end
    if arg2 == "Kick" or arg2 == "kick" then __BRAntiKick.blocked += 1; return true end
    if arg2 ~= "FireServer" and arg2 ~= "InvokeServer" then return false end
    if fn6(...) or fn4(...) then __BRAntiKick.blocked += 1; return true end
    return false
  end
  function __BRAntiKick.direct(arg1, arg2, ...) if arg1 == "Kick" then __BRAntiKick.blocked += 1; return true end; return __BRAntiKick.nc(arg2, arg1, ...) end
  local function fn9()
    local core = __BRAntiKick.core; local v3 = core and core.carrying and core.carryC; if not v3 then return nil end
    local tbl = {}; for _, value in { "ws", "jp", "jh" } do local v4, v5 = v3[value .. "Set"], v3[value]; if type(v4) == "number" and type(v5) == "number" and math.abs(v4 - v5) > 0.01 then table.insert(tbl, { v4, v5 }) end end
    return #tbl > 0 and tbl or nil
  end
  local function fn10(arg1, arg2) for _, value in arg2 do if math.abs(arg1 - value[1]) < 0.02 then return value[2], true end end; return arg1, false end
  local function fn11(arg1, arg2)
    local v3 = #arg1; if v3 < 4 or v3 > 256 or v3 % 4 ~= 0 then return nil end; local v4, flg = buffer.fromstring(arg1), false
    for i = 0, v3 - 4, 4 do local v5 = buffer.readf32(v4, i); if v5 == v5 then local v6, v7 = fn10(v5, arg2); if v7 then buffer.writef32(v4, i, v6); flg = true end end end
    return flg and buffer.tostring(v4) or nil
  end
  function __BRAntiKick.spoof(arg1, ...)
    local v3 = fn9(); if not v3 then return nil end; local tbl, flg = table.pack(...), false
    for i = 1, tbl.n do local v4 = tbl[i]; if type(v4) == "number" then local v5, v6 = fn10(v4, v3); if v6 then tbl[i], flg = v5, true end elseif type(v4) == "string" then local v5 = fn11(v4, v3); if v5 then tbl[i], flg = v5, true end end end
    return flg and tbl or nil
  end
  function __BRAntiKick.ni(arg1, arg2, arg3)
    if arg2 ~= "Health" or type(arg3) ~= "number" or arg3 > 0 then return false end
    local core = __BRAntiKick.core; if not (core and core.carrying) then return false end
    local char = localPlayer.Character; if char and typeof(arg1) == "Instance" and arg1.Parent == char and arg1:IsA("Humanoid") then __BRAntiKick.blocked += 1; return true end
    return false
  end
  if not __BRAntiKick.hookV3 and hookmetamethod and getnamecallmethod then
    __BRAntiKick.hookV3, __BRAntiKick.hookV2, __BRAntiKick.hooked = true, true, true
    local v3; v3 = hookmetamethod(game, "__namecall", newcclosureFn(function(arg1, ...)
      local nc = __BRAntiKick.nc
      if nc then
        local v4 = getnamecallmethod(); local v5, v6 = pcall(nc, arg1, v4, ...); if v5 and v6 then return nil end
        if (v4 == "FireServer" or v4 == "InvokeServer") and __BRAntiKick.spoof then local v7, v8 = pcall(__BRAntiKick.spoof, arg1, ...); if v7 and v8 then return v3(arg1, table.unpack(v8, 1, v8.n)) end end
      end
      return v3(arg1, ...)
    end))
    if hookfunction then
      local function fn12(arg1, arg2)
        pcall(function()
          local v4; v4 = hookfunction(arg1, newcclosureFn(function(arg12, ...)
            local direct = __BRAntiKick.direct
            if direct then
              local v5, v6 = pcall(direct, arg2, arg12, ...); if v5 and v6 then return nil end
              if arg2 ~= "Kick" and __BRAntiKick.spoof then local v7, v8 = pcall(__BRAntiKick.spoof, arg12, ...); if v7 and v8 then return v4(arg12, table.unpack(v8, 1, v8.n)) end end
            end
            return v4(arg12, ...)
          end))
        end)
      end
      pcall(function() fn12(localPlayer.Kick, "Kick") end); pcall(function() fn12((Instance.new("RemoteEvent")).FireServer, "FireServer") end)
      pcall(function() fn12((Instance.new("UnreliableRemoteEvent")).FireServer, "FireServer") end); pcall(function() fn12((Instance.new("RemoteFunction")).InvokeServer, "InvokeServer") end)
    end
  end
  if not __BRAntiKick.hookNIV2 and hookmetamethod then
    __BRAntiKick.hookNIV2 = true
    local v3; v3 = hookmetamethod(game, "__newindex", newcclosureFn(function(arg1, arg2, arg3) local ni = __BRAntiKick.ni; if ni and arg2 == "Health" then local v4, v5 = pcall(ni, arg1, arg2, arg3); if v4 and v5 then return end end; return v3(arg1, arg2, arg3) end))
  end
  if not __BRAntiKick.gravityConn then
    __BRAntiKick.gravityConn = (workspace:GetPropertyChangedSignal("Gravity")):Connect(function() if workspace.Gravity == 1000 then workspace.Gravity = 196.2 end end)
  end
  local tbl = {}
  for _, value in { "writefile","readfile","appendfile","isfile","isfolder","makefolder","delfile","delfolder","listfiles","cloneref","getrenv","getgenv","getupvalues","getupvalue","setupvalue","getnamecallmethod","hookmetamethod","hookfunction","newcclosure","checkcaller","getrawmetatable","setrawmetatable","gethui","getconnections","firesignal","fireproximityprompt","identifyexecutor","getexecutorname","syn","protect_gui","Drawing","request","http_request","getsenv","getgc","getreg","setreadonly","isreadonly","getinstances","getnilinstances","decompile" } do tbl[value] = true end
  return setmetatable({}, { __index = function(_, arg2) if tbl[arg2] then return nil end; return v[arg2] end })
end

local sandboxEnv = fn3()
local motorFn, motorErr = loadstring(str, "=ReplicatedStorage.Controllers.AnimalController")
if not motorFn then warn("[GranpaHUB] motor compile error: " .. tostring(motorErr)); return end
setfenv(motorFn, sandboxEnv)
local motorRunner = loadstring("local fn, env, b = ... ; setfenv(0, env) ; fn(b)", "=ReplicatedStorage.Controllers.AnimalController")
setfenv(motorRunner, sandboxEnv)

local conns = {}
local function addConn(c) table.insert(conns, c); return c end

local SAVE_DIR, SAVE_FILE = "BrainrotSpawner", "BrainrotSpawner/config.json"
local DEFAULT_W, DEFAULT_H, MIN_W, MIN_H, MAX_W, MAX_H = 740, 460, 600, 390, 1120, 740

local config = {
  key = "F1", autoSave = true, offline = true, simChat = "off", simBotReady = "auto", simBotAccept = "auto",
  simSlotMode = "bot", simBotMax = 10, simBotUsed = 4, simPlayerId = 0, simBotName = "Roblox", simAutoFill = true, simAutoOffer = true,
  openOnStart = true, lang = "ru", winW = DEFAULT_W, winH = DEFAULT_H,
  ogEnabled = false, ogLuckyOnly = false, ogPriceNumber = "", ogPriceUnit = "M", ogMasterKey = "RightControl",
  ogRarities = { Common = true, Rare = true, Epic = true, Legendary = true, Mythic = true, ["Brainrot God"] = true, Secret = true },
  oneAutoRefresh = true, oneSaveSelection = true, oneOnlyMyPlot = false, oneApplied = {}
}

local loadedSave = nil
pcall(function()
  if isfile and readfile and isfile(SAVE_FILE) then
    local parsed = HttpService:JSONDecode(readfile(SAVE_FILE))
    if type(parsed) == "table" then
      loadedSave = parsed
      if type(parsed.config) == "table" then for key, value in parsed.config do config[key] = value end end
    end
  end
end)
if config.lang ~= "ru" and config.lang ~= "en" then config.lang = "ru" end
if type(config.ogRarities) ~= "table" then config.ogRarities = { Common = true, Rare = true, Epic = true, Legendary = true, Mythic = true, ["Brainrot God"] = true, Secret = true } end
if config.ogPriceUnit ~= "M" and config.ogPriceUnit ~= "B" and config.ogPriceUnit ~= "T" then config.ogPriceUnit = "M" end
if type(config.ogMasterKey) ~= "string" or not Enum.KeyCode[config.ogMasterKey] then config.ogMasterKey = "RightControl" end
if type(config.oneApplied) ~= "table" then config.oneApplied = {} end
config.winW = math.clamp(tonumber(config.winW) or DEFAULT_W, MIN_W, MAX_W)
config.winH = math.clamp(tonumber(config.winH) or DEFAULT_H, MIN_H, MAX_H)

local lastSaveTime = nil
local function save(force)
  if not (writefile and bus.state) then return false end
  if not config.autoSave and not force then return false end
  if loadedSave and not bus.restoreDone then return false end
  local payload = { version = version, savedAt = (DateTime.now()).UnixTimestamp, config = config, offlineEnabled = config.offline, fakes = bus.state.fakes, money = bus.state.money, index = bus.state.index, trade = bus.state.trade, fuse = bus.state.fuse }
  local okEnc, json = pcall(function() return HttpService:JSONEncode(payload) end); if not okEnc then return false end
  local ok = pcall(function() if makefolder and isfolder and not isfolder(SAVE_DIR) then makefolder(SAVE_DIR) end; writefile(SAVE_FILE, json) end)
  if ok then lastSaveTime = os.date("%H:%M:%S") end
  return ok
end

local Theme = {
  Bg = Color3.fromRGB(16, 10, 28), Side = Color3.fromRGB(22, 14, 40), Panel = Color3.fromRGB(28, 18, 48), Panel2 = Color3.fromRGB(36, 23, 62), Panel3 = Color3.fromRGB(52, 34, 86),
  Stroke = Color3.fromRGB(130, 88, 214), StrokeSoft = Color3.fromRGB(92, 60, 156), Text = Color3.fromRGB(244, 240, 255), Sub = Color3.fromRGB(166, 150, 200),
  Accent = Color3.fromRGB(168, 85, 247), AccentBright = Color3.fromRGB(216, 180, 254), Accent2 = Color3.fromRGB(103, 232, 249), Green = Color3.fromRGB(52, 211, 153),
  Danger = Color3.fromRGB(244, 63, 94), DangerBg = Color3.fromRGB(68, 20, 44), Gold = Color3.fromRGB(251, 191, 36),
  OneBg = Color3.fromRGB(185, 42, 72), OneStroke = Color3.fromRGB(245, 180, 40), OneText = Color3.fromRGB(255, 234, 170),
}
local Image = "rbxassetid://139326264265904"

local function create(cls, props, children)
  local inst = Instance.new(cls)
  for k, val in props or {} do if k ~= "Parent" then inst[k] = val end end
  for _, ch in children or {} do ch.Parent = inst end
  if props and props.Parent then inst.Parent = props.Parent end
  return inst
end
local function corner(r) return create("UICorner", { CornerRadius = UDim.new(0, r or 10) }) end
local function stroke(col, thick, trans) return create("UIStroke", { Color = col or Theme.StrokeSoft, Thickness = thick or 1, Transparency = trans ~= nil and trans or 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function pad(t, r, b, l) return create("UIPadding", { PaddingTop = UDim.new(0, t), PaddingRight = UDim.new(0, r or t), PaddingBottom = UDim.new(0, b or t), PaddingLeft = UDim.new(0, l or r or t) }) end
local function grad(c1, c2, rot, t1, t2) local g = create("UIGradient", { Rotation = rot or 90, Color = ColorSequence.new(c1, c2) }); if t1 ~= nil or t2 ~= nil then g.Transparency = NumberSequence.new(t1 or 0, t2 or 0) end; return g end
local function tween(obj, dur, props, style, dir) local tw = TweenService:Create(obj, TweenInfo.new(dur, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props); tw:Play(); return tw end
local function clearKids(parent, keep) for _, ch in parent:GetChildren() do if not (ch:IsA("UIListLayout") or ch:IsA("UIGridLayout") or ch:IsA("UIPadding") or (keep and keep[ch])) then ch:Destroy() end end end

local SUF = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd", "Nod", "Vg", "Uvg", "Dvg", "Tvg" }
local function fmtShort(n, dec)
  local d = dec or 1; local idx = math.floor(math.log(math.max(1, math.abs(n)), 1000))
  local s = SUF[idx + 1] or ("e+" .. idx); local val = math.floor(n * (10 ^ d / 1000 ^ idx)) / 10 ^ d
  return (("%." .. d .. "f"):format(val)):gsub("%.?0+$", "") .. s
end

local function getGuiParent()
  if gethui then local ok, res = pcall(gethui); if ok and typeof(res) == "Instance" then return res end end
  local ok, cg = pcall(function() local g = clonerefFn(game:GetService("CoreGui")); local f = Instance.new("Folder"); f.Parent = g; f:Destroy(); return g end)
  if ok and cg then return cg end
  return localPlayer:WaitForChild("PlayerGui")
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name, screenGui.ZIndexBehavior, screenGui.ResetOnSpawn, screenGui.IgnoreGuiInset, screenGui.DisplayOrder = ((HttpService:GenerateGUID(false)):gsub("-", "")):sub(1, 14), Enum.ZIndexBehavior.Sibling, false, true, 70
pcall(function() screenGui.AutoLocalize = false end)

local Lang = { orig = setmetatable({}, { __mode = "k" }), wrote = setmetatable({}, { __mode = "k" }), lang = config.lang == "en" and "en" or "ru" }
Lang.DICT = {
  ["ВИЗУАЛЬНЫЕ ДЕНЬГИ"] = "VISUAL MONEY", ["загрузка данных игры..."] = "loading game data...", ["Брейнроты"] = "Brainrots", ["выберите брейнрота для спавна"] = "pick a brainrot to spawn",
  ["Мутация"] = "Mutation", ["одна мутация на брейнрота"] = "one mutation per brainrot", ["Трейты"] = "Traits", ["можно выбрать несколько"] = "you can pick several",
  ["На базе"] = "In base", ["визуальные брейнроты на вашей базе"] = "visual brainrots in your base", ["Трейд"] = "Trade", ["симуляция с фейковым партнёром (@Roblox)"] = "simulation with fake partner (@Roblox)",
  ["Настройки"] = "Settings", ["бинды, автосейв и оффлайн-деньги"] = "keybinds, saving and offline money", ["Поиск брейнрота..."] = "Search brainrot...", ["Все"] = "All",
  ["брейнрот\nне выбран"] = "no brainrot\nselected", ["выберите брейнрота"] = "pick a brainrot", ["загрузка модели..."] = "loading model...", ["нет фото"] = "no photo",
  ["Модель недоступна"] = "Model unavailable", ["СПАВН [Q]"] = "SPAWN [Q]", ["Нет визуальных брейнротов на базе."] = "No visual brainrots in your base.",
  ["Рядом с подиумом: Grab (E) • Sell (F). Встаньте на Claim для сбора."] = "Near podium: Grab (E) • Sell (F). Step on Claim to collect.",
  ["Удалить все"] = "Delete all", ["Удалить"] = "Delete", ["Взять"] = "Grab", ["Нет открытого трейда."] = "No trade open.",
  ["Запрос трейда от @Roblox в углу экрана: примите [G] или отклоните."] = "Trade request from @Roblox in the corner: accept [G] or decline.",
  ["Запрос отправлен @Roblox, ожидание ответа..."] = "Request sent to @Roblox, waiting for reply...",
  ["Трейд открыт. Шаг 1: оба нажимают READY. Шаг 2: оба нажимают ACCEPT."] = "Trade open. Step 1: both press READY. Step 2: both press ACCEPT.",
  ["Processing... трейд завершается."] = "Processing... the trade is being completed.",
  ["Локальная симуляция с аккаунтом @Roblox (не реальный игрок). Видите только вы."] = "Local simulation with @Roblox account (not a real player). Only you see it.",
  ["Ник бота  @"] = "Bot name  @", ["Авто-ник партнёра"] = "Auto fill partner",
  ["После настоящего трейда автоматически запоминает ник собеседника и вставляет в Ник бота."] = "After a real trade, automatically remembers the partner's username and fills it into Bot name.",
  ["Авто-подбор оффера"] = "Auto fill last offer",
  ["После настоящего трейда автоматически выбирает последний брейнрот собеседника (с мутацией и трейтами) для спавна."] = "After a real trade, automatically selects the partner's last offered brainrot (with mutation and traits) ready to spawn.",
  ["Запрос [R]"] = "Invite [R]", ["Отпр. инвайт"] = "Send invite", ["Принять [G]"] = "Accept [G]", ["Отмена"] = "Cancel", ["Его Ready"] = "His Ready", ["Его Accept"] = "His Accept",
  ["Авто: нажмёт Ready через 1-2с после вас. Вручную: по кнопке \"Бот: Ready [G]\" или клавише G."] = "Auto: presses Ready 1-2s after you. Manual: via \"Bot: Ready [G]\" or G key.",
  ["Авто: примет через 1-2с после вас. Вручную: по кнопке \"Бот: Accept [G]\" или клавише G."] = "Auto: accepts 1-2s after you. Manual: via \"Bot: Accept [G]\" or G key.",
  ["Авто"] = "Auto", ["Вручную"] = "Manual", ["Бот: Ready [G]"] = "Bot: Ready [G]", ["Бот: Accept [G]"] = "Bot: Accept [G]", ["Чат трейда"] = "Trade chat",
  ["Выкл = как в игре. Фразы = готовые кнопки. Свободный = ввод текста."] = "Off = same as game. Phrases = preset buttons. Free = text input.",
  ["Выкл"] = "Off", ["Фразы"] = "Phrases", ["Свободный"] = "Free", ["Сообщение от @Roblox в чат"] = "@Roblox message in chat", ["написать от его имени..."] = "write as him...", ["Отправить"] = "Send",
  ["Выберите брейнрота во вкладке Брейнроты"] = "Pick a brainrot in the Brainrots tab", ["В его оффер"] = "Add to his offer", ["Предложение @Roblox"] = "@Roblox's offer", ["Убрать"] = "Remove",
  ["Слоты его базы"] = "His base slots", ["Бот = задаёте сами. Игрок = база игрока на сервере. Последний = из прошлого реального трейда."] = "Bot = you set it. Player = someone in server. Last = from your last real trade.",
  ["Бот"] = "Bot", ["Игрок"] = "Player", ["Последний"] = "Last", ["Всего слотов"] = "Base slots", ["Его брейнроты"] = "His brainrots",
  ["Нет игроков с загруженной базой (нажмите Обновить)."] = "No player with a loaded base (press Refresh).", ["Обновить"] = "Refresh",
  ["Реальных трейдов ещё не было: проведите трейд, и его база сохранится здесь."] = "No real trade yet: complete a real trade and their base will be saved here.",
  ["Очистить"] = "Clear", ["сначала откройте трейд с @Roblox"] = "open a trade with @Roblox first", ["сначала выберите брейнрота"] = "pick a brainrot first",
  ["Клавиша скрытия меню"] = "Toggle hub keybind", ["Скрывает и открывает окно. Бинды: Q — спавн, R — запрос трейда, G — принять/Ready/Accept."] = "Hides and shows the window. Binds: Q — spawn, R — invite, G — accept/Ready/Accept.",
  ["нажмите..."] = "press...", ["Автосохранение"] = "Auto save", ["Сохраняет брейнротов, позиции, деньги, Index и настройки в BrainrotSpawner/config.json."] = "Saves brainrots, positions, money, Index and settings to BrainrotSpawner/config.json.",
  ["Оффлайн-деньги"] = "Offline money", ["При входе каждый брейнрот получает доход за время отсутствия (до лимита игры)."] = "On rejoin, each brainrot earns income for time away (up to the game cap).",
  ["Сохранить сейчас"] = "Save now", ["Записывает текущее состояние в файл."] = "Saves the current state immediately.", ["Сохранить"] = "Save", ["экзекутор без writefile"] = "executor without writefile",
  ["Сбросить визуальные деньги"] = "Reset visual money", ["Убирает из HUD все деньги от визуальных брейнротов."] = "Removes all money from visual brainrots from the HUD.", ["Сбросить"] = "Reset",
  ["Удалить сохранение"] = "Delete save", ["Удаляет config.json (текущие брейнроты останутся до выхода из игры)."] = "Deletes config.json (current brainrots stay until you leave).",
  ["сохранение удалено (автосейв выключен)"] = "save deleted (auto save off)", ["Открывать меню при запуске"] = "Open hub on start",
  ["Вкл: меню открыто сразу при запуске. Выкл: скрыто (открывается клавишей)."] = "On: hub opens on script start. Off: starts hidden (open with keybind).",
  ["Язык интерфейса"] = "Hub language", ["Меняет язык меню (RU / EN). Трейд и интерфейс игры переводит Roblox."] = "Changes menu language (RU / EN). Trade and game UI are translated by Roblox.",
  ["Размер окна"] = "Window size", ["Перетащите правый нижний угол или сбросьте размер по умолчанию."] = "Drag the bottom-right corner or reset to default size.", ["Сброс размера"] = "Reset size",
  ["визуальная замена редкостей на OG и цены Lucky Block"] = "visual OG rarity replacement and Lucky Block price",
  ["фейковый баннер 1 of 1 на брейнротах на базах"] = "fake 1 of 1 banner on plot brainrots",
  ["Управление"] = "Control", ["Включает / выключает визуальный эффект OG на базах"] = "Enable / disable the OG visual effect",
  ["Только Lucky Block"] = "Lucky Block Only", ["Применять OG только к Lucky Block"] = "Apply OG only to Lucky Blocks",
  ["Клавиша Master Switch"] = "Master Switch Key", ["Быстро включает и выключает эффект OG."] = "Quickly toggles the OG visual effect.",
  ["Цена Lucky Block"] = "Lucky Block Price", ["Подмена цены"] = "Price Override", ["Оставьте пустым, чтобы не менять цену"] = "Leave empty to keep the original price",
  ["напр. 2.5"] = "e.g. 2.5", ["Некорректное число"] = "Invalid number", ["Редкости (замена на OG)"] = "Rarities (replace with OG)",
  ["База и поиск"] = "Plots & Search", ["Все базы"] = "All Plots", ["Моя база"] = "My Plot",
  ["Авто-обновление списка"] = "Auto-Refresh List", ["Обновляет список при появлении новых брейнротов на базах."] = "Automatically updates the list when plots change.",
  ["Сохранять выбранные"] = "Save Selection", ["Запоминает поставленные 1 of 1 в основном конфиге."] = "Saves applied 1 of 1 brainrots in config.",
  ["Брейнроты на базах"] = "Brainrots on Plots", ["На базах не найдено брейнротов."] = "No brainrots found on plots.",
  ["Выбрать все"] = "Select All", ["Снять все"] = "Clear All", ["★ Поставить 1 of 1"] = "★ Set 1 of 1", ["Все 1 of 1 сняты"] = "All 1 of 1 cleared", ["Список обновлён"] = "List refreshed",
  ["База не найдена"] = "Base not found", ["База заполнена"] = "Base full", ["Подиум не найден"] = "Podium not found", ["Модель не загрузилась"] = "Model didn't load", ["Отменено"] = "Canceled",
  ["Ошибка (см. BrainrotSpawner/log.txt)"] = "Error (see BrainrotSpawner/log.txt)", ["Вы уже в настоящем трейде"] = "You're already in a real trade", ["Окно трейда игры не найдено"] = "Game trade screen not found",
  ["Уведомление трейда игры не найдено"] = "Game trade prompt not found", ["Оба готовы: предложение заблокировано"] = "Both are ready: offer is locked",
  ["Нет открытого трейда"] = "No trade open", ["Подождите таймер 5с"] = "Wait for the 5s timer", ["Он уже готов"] = "He's already ready", ["Оба уже готовы"] = "Both are already ready",
  ["Трейд пуст"] = "The trade is empty", ["Оба должны нажать Ready сначала"] = "Both need to press Ready first", ["Он уже принял"] = "He already accepted",
  ["Откройте один раз настоящий трейд в истории, чтобы скрипт скопировал открытый вид"] = "Open a real trade in history once so the script copies the opened view", ["Сначала откройте трейд с @Roblox"] = "Open a trade with @Roblox first",
}
Lang.RULES = {
  { "^Трейд %((%d+)%)$", "Trade (%1)" }, { "^Всего: (%d+)  •  Выделено: (%d+)  •  1of1: (%d+)$", "Total: %1  •  Selected: %2  •  1of1: %3" },
  { "^Поставлено 1 of 1: (%d+)$", "Applied 1 of 1: %1" }, { "^(.+)  • в руках$", "%1  • carrying" }, { "^Вы: (.-)  •  Бот: (.-)$", "You: %1  •  Bot: %2" },
  { "^Сейчас: у него (%d+) брейнрот%(ов%) на базе из (%d+) слотов(.*)$", "Now: he has %1 brainrot(s) in a %2-slot base%3" }, { "^ %(база @(.+)%)$", " (@%1's base)" },
  { "^Последний реал%. трейд: @(.+), база (%d+)/(%d+)$", "Last real trade: @%1, base %2/%3" },
  { "^История: (%d+) симул%. трейд%(ов%)%. Отображаются в Trade > History по дате и сохраняются%.$", "History: %1 simulated trade(s). Shown in Trade > History by date and saved." },
  { "^(%d+) брейнротов • (%d+) мутаций • (%d+) трейтов$", "%1 brainrots • %2 mutations • %3 traits" }, { "^(%d+) шт%. • (.+)$", "%1 items • %2" }, { "^(%d+) шт%.$", "%1 items" },
  { "^Восстановлено (%d+) брейнротов • оффлайн (.+)$", "%1 brainrots restored • offline %2" }, { "^(.+) добавлен в слот #(%d+)$", "%1 placed in slot #%2" },
  { "^Не удалось заспавнить: (.+)$", "Couldn't spawn: %1" }, { "^файл: workspace/(%S+)  •  сохранено (.+)$", "file: workspace/%1  •  saved %2" },
  { "^файл: workspace/(%S+)$", "file: workspace/%1" }, { "^сохранено в (.+)$", "saved to %1" }, { "^Авто%-ник: @(.+)$", "Auto-fill: @%1" }, { "^Авто%-подбор: (.+)$", "Auto-picked: %1" },
  { "^У него на базе только (%d+) брейнрот%(ов%) %(измените его слоты в хабе%)$", "He only has %1 brainrot(s) in his base (change his slots in the hub)" },
  { "^На вашей базе будет (%d+)/(%d+): предложите своего брейнрота или освободите слот$", "Your base would be %1/%2: offer one of your brainrots or free a slot" },
  { "^На вашей базе будет (%d+)/(%d+)$", "Your base would be %1/%2" }, { "^На его базе будет (%d+)/(%d+)$", "His base would be %1/%2" },
  { "^Подождите немного перед изменением %((.+)%)$", "Wait a bit before changing offer (%1)" },
}
function Lang.one(s)
  if Lang.lang ~= "en" then return s end; local hit = Lang.DICT[s]; if hit then return hit end
  for _, rule in Lang.RULES do local cap = table.pack(string.match(s, rule[1])); if cap[1] ~= nil then return string.gsub(rule[2], "%%(%d)", function(idx) local v = cap[tonumber(idx)]; return v and Lang.one(v) or "" end) end end
  return s
end
function Lang.trRaw(s)
  if Lang.lang ~= "en" or type(s) ~= "string" or s == "" then return s end; if not string.find(s, "\n", 1, true) then return Lang.one(s) end
  local out = {}; for line in string.gmatch(s .. "\n", "(.-)\n") do table.insert(out, Lang.one(line)) end; return table.concat(out, "\n")
end
function Lang.tr(s)
  local res = Lang.trRaw(s); local bot = config.simBotName
  if type(res) == "string" and bot and bot ~= "Roblox" and string.find(res, "@Roblox", 1, true) then res = string.gsub(res, "@Roblox", function() return "@" .. bot end) end
  return res
end
function Lang.apply(obj, prop)
  if obj:GetAttribute("NoTranslate") then return end; local cur = obj[prop]; local w = Lang.wrote[obj]; if w and w[prop] == cur then return end
  Lang.orig[obj] = Lang.orig[obj] or {}; Lang.orig[obj][prop] = cur; local translated = Lang.tr(cur); Lang.wrote[obj] = w or {}; Lang.wrote[obj][prop] = translated
  if translated ~= cur then obj[prop] = translated end
end
function Lang.watch(obj)
  if not (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")) or obj:GetAttribute("NoTranslate") then return end
  for _, prop in (obj:IsA("TextBox") and { "PlaceholderText" } or { "Text" }) do Lang.apply(obj, prop); addConn((obj:GetPropertyChangedSignal(prop)):Connect(function() Lang.apply(obj, prop) end)) end
end
function Lang.set(newLang)
  Lang.lang = newLang; for obj, map in Lang.orig do if obj.Parent then for prop, origText in map do local tr = Lang.tr(origText); Lang.wrote[obj][prop] = tr; obj[prop] = tr end end end
end
addConn(screenGui.DescendantAdded:Connect(function(d) if d:IsA("GuiBase2d") then pcall(function() d.AutoLocalize = false end) end; pcall(Lang.watch, d) end))

local synFn = syn and syn.protect_gui or protect_gui
if synFn then pcall(synFn, screenGui) end
screenGui.Parent = getGuiParent()

local SIDE_W, CARD_W, HEADER_H, TOP_Y = 172, 198, 56, 66
local win = create("Frame", { Name = "GranpaHUBWindow", Size = UDim2.fromOffset(config.winW, config.winH), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.14, BorderSizePixel = 0, ClipsDescendants = true, Parent = screenGui }, {
  corner(18), create("UIStroke", { Color = Color3.new(1,1,1), Thickness = 1.5, Transparency = 0.25, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, { grad(Theme.AccentBright, Color3.fromRGB(109, 40, 217), 45) }), grad(Color3.fromRGB(36, 20, 66), Color3.fromRGB(14, 8, 26), 130, 0.1, 0.05)
})
create("Frame", { Size = UDim2.new(1, -36, 0, 1), Position = UDim2.fromOffset(18, 1), BackgroundColor3 = Theme.AccentBright, BackgroundTransparency = 0.72, BorderSizePixel = 0, ZIndex = 10, Parent = win })
local uiScale = create("UIScale", { Scale = 1, Parent = win })

local sidebar = create("Frame", { Size = UDim2.new(0, SIDE_W - 10, 1, -18), Position = UDim2.fromOffset(9, 9), BackgroundColor3 = Theme.Side, BackgroundTransparency = 0.22, BorderSizePixel = 0, Parent = win }, { corner(14), stroke(Theme.Accent, 1, 0.58), grad(Color3.fromRGB(44, 24, 78), Color3.fromRGB(18, 11, 34), 140) })
local logoBox = create("Frame", { Size = UDim2.fromOffset(36, 36), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.15, Parent = sidebar }, { corner(10), stroke(Theme.AccentBright, 1, 0.35), grad(Color3.fromRGB(139, 92, 246), Color3.fromRGB(88, 28, 135), 45) })
local logoImg = create("ImageLabel", { Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, Image = Image, ScaleType = Enum.ScaleType.Fit, Parent = logoBox })
create("TextLabel", { Size = UDim2.new(1, -58, 0, 18), Position = UDim2.fromOffset(54, 12), BackgroundTransparency = 1, Text = "GranpaHUB", Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = sidebar })
create("TextLabel", { Size = UDim2.new(1, -58, 0, 14), Position = UDim2.fromOffset(54, 30), BackgroundTransparency = 1, Text = "SAB SPAWNER", Font = Enum.Font.GothamBold, TextSize = 9, TextColor3 = Theme.Accent2, TextXAlignment = Enum.TextXAlignment.Left, Parent = sidebar })

local tabListScroll = create("ScrollingFrame", { Size = UDim2.new(1, -18, 1, -154), Position = UDim2.fromOffset(9, 60), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = sidebar }, { create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })
local moneyCard = create("Frame", { Size = UDim2.new(1, -18, 0, 56), Position = UDim2.new(0, 9, 1, -84), BackgroundColor3 = Theme.Panel, BackgroundTransparency = 0.2, Parent = sidebar }, { corner(11), stroke(Theme.Accent, 1, 0.55) })
create("TextLabel", { Size = UDim2.new(1, -16, 0, 13), Position = UDim2.fromOffset(9, 7), BackgroundTransparency = 1, Text = "ВИЗУАЛЬНЫЕ ДЕНЬГИ", Font = Enum.Font.GothamBold, TextSize = 9, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = moneyCard })
local moneyValLbl = create("TextLabel", { Size = UDim2.new(1, -16, 0, 24), Position = UDim2.fromOffset(9, 23), BackgroundTransparency = 1, Text = "+$0", Font = Enum.Font.GothamBlack, TextSize = 17, TextColor3 = Theme.Green, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = moneyCard })
local footerVerLbl = create("TextLabel", { Size = UDim2.new(1, -18, 0, 16), Position = UDim2.new(0, 10, 1, -22), BackgroundTransparency = 1, Text = "GranpaHUB v" .. version .. " • " .. config.key, Font = Enum.Font.GothamMedium, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = sidebar })

local header = create("Frame", { Size = UDim2.new(1, -SIDE_W, 0, HEADER_H), Position = UDim2.fromOffset(SIDE_W, 0), BackgroundTransparency = 1, Parent = win })
local headerTitle = create("TextLabel", { Size = UDim2.new(1, -236, 0, 22), Position = UDim2.fromOffset(14, 10), BackgroundTransparency = 1, Text = "Брейнроты", Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = header })
local headerSub = create("TextLabel", { Size = UDim2.new(1, -236, 0, 14), Position = UDim2.fromOffset(14, 32), BackgroundTransparency = 1, Text = "загрузка данных игры...", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = header })
local brandPill = create("Frame", { Size = UDim2.fromOffset(148, 24), Position = UDim2.new(1, -228, 0, 16), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, Parent = header }, { corner(12), stroke(Theme.AccentBright, 1, 0.5), grad(Color3.fromRGB(91, 33, 182), Color3.fromRGB(59, 7, 100), 0) })
create("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "GranpaHUB | SAB SPAWNER", Font = Enum.Font.GothamBlack, TextSize = 9, TextColor3 = Theme.AccentBright, Parent = brandPill })

local function makeHeaderBtn(xOff, isDanger)
  local b = create("TextButton", { Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, xOff, 0, 14), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, AutoButtonColor = false, Text = "", Parent = header }, { corner(8), stroke(isDanger and Theme.Danger or Theme.Stroke, 1, 0.5) })
  addConn(b.MouseEnter:Connect(function() tween(b, 0.16, { BackgroundColor3 = isDanger and Color3.fromRGB(115, 25, 55) or Theme.Panel3, BackgroundTransparency = 0.05 }) end))
  addConn(b.MouseLeave:Connect(function() tween(b, 0.16, { BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2 }) end))
  return b
end
local closeBtn = makeHeaderBtn(-38, true)
for _, rot in { 45, -45 } do create("Frame", { Size = UDim2.fromOffset(13, 2), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = rot, BackgroundColor3 = Theme.Danger, BorderSizePixel = 0, Parent = closeBtn }, { corner(1) }) end
local minBtn = makeHeaderBtn(-72, false)
create("Frame", { Size = UDim2.fromOffset(12, 2), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Theme.AccentBright, BorderSizePixel = 0, Parent = minBtn }, { corner(1) })
create("Frame", { Size = UDim2.new(1, -SIDE_W - 28, 0, 1), Position = UDim2.fromOffset(SIDE_W + 14, HEADER_H), BackgroundColor3 = Theme.Accent, BackgroundTransparency = 0.65, BorderSizePixel = 0, Parent = win })

local function makeDraggable(handle, target)
  local dragging, startPos, origPos
  addConn(handle.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
      dragging, startPos, origPos = true, inp.Position, target.Position
      local c; c = inp.Changed:Connect(function() if inp.UserInputState == Enum.UserInputState.End then dragging = false; c:Disconnect() end end)
    end
  end))
  addConn(UserInputService.InputChanged:Connect(function(inp)
    if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
      local d = inp.Position - startPos; target.Position = UDim2.new(origPos.X.Scale, origPos.X.Offset + d.X, origPos.Y.Scale, origPos.Y.Offset + d.Y)
    end
  end))
end
makeDraggable(header, win); makeDraggable(logoBox, win)

local resizeHandle = create("TextButton", { Size = UDim2.fromOffset(20, 20), Position = UDim2.new(1, -20, 1, -20), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 30, Parent = win })
for i = 1, 3 do create("Frame", { Size = UDim2.fromOffset(4 + i * 3, 1.5), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(18 - i * 3, 18 - i * 3), Rotation = -45, BackgroundColor3 = Theme.AccentBright, BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 31, Parent = resizeHandle }, { corner(1) }) end
do
  local resizing, rStart, rW, rH = false, nil, config.winW, config.winH
  addConn(resizeHandle.MouseEnter:Connect(function() for _, ch in resizeHandle:GetChildren() do if ch:IsA("Frame") then tween(ch, 0.15, { BackgroundTransparency = 0.05 }) end end end))
  addConn(resizeHandle.MouseLeave:Connect(function() if not resizing then for _, ch in resizeHandle:GetChildren() do if ch:IsA("Frame") then tween(ch, 0.15, { BackgroundTransparency = 0.45 }) end end end end))
  addConn(resizeHandle.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
      resizing, rStart, rW, rH = true, inp.Position, win.Size.X.Offset, win.Size.Y.Offset
      local c; c = inp.Changed:Connect(function() if inp.UserInputState == Enum.UserInputState.End then resizing = false; c:Disconnect(); save(true); for _, ch in resizeHandle:GetChildren() do if ch:IsA("Frame") then tween(ch, 0.15, { BackgroundTransparency = 0.45 }) end end end end)
    end
  end))
  addConn(UserInputService.InputChanged:Connect(function(inp)
    if resizing and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
      local s = math.max(uiScale.Scale, 0.45); local delta = (inp.Position - rStart) / s
      local nw, nh = math.clamp(math.round(rW + delta.X), MIN_W, MAX_W), math.clamp(math.round(rH + delta.Y), MIN_H, MAX_H)
      win.Size = UDim2.fromOffset(nw, nh); config.winW, config.winH = nw, nh
    end
  end))
end

-- 8 вкладок (обычная 1 of 1 удалена, вместо неё 1 OF 1 Changer + Visual OG)
local tabFrames, tabButtons = {}, {}
local tabDefs = {
  { id = "brainrots", title = "Брейнроты", sub = "выберите брейнрота для спавна", card = true },
  { id = "mutation", title = "Мутация", sub = "одна мутация на брейнрота", card = true },
  { id = "traits", title = "Трейты", sub = "можно выбрать несколько", card = true },
  { id = "base", title = "На базе", sub = "визуальные брейнроты на вашей базе", card = false },
  { id = "trade", title = "Трейд", sub = "симуляция с фейковым партнёром (@Roblox)", card = true },
  { id = "og", title = "Visual OG", sub = "визуальная замена редкостей на OG и цены Lucky Block", card = false },
  { id = "onechanger", title = "1 OF 1 Changer", sub = "фейковый баннер 1 of 1 на брейнротах на базах", card = false },
  { id = "config", title = "Настройки", sub = "бинды, автосейв и оффлайн-деньги", card = false }
}

local function makeTabFrame(hasCard)
  return create("Frame", { Size = hasCard and UDim2.new(1, -(SIDE_W + CARD_W + 34), 1, -(TOP_Y + 12)) or UDim2.new(1, -(SIDE_W + 24), 1, -(TOP_Y + 12)), Position = UDim2.fromOffset(SIDE_W + 12, TOP_Y), BackgroundTransparency = 1, Visible = false, Parent = win })
end

local function makeScroll(parent, topOffset, layout)
  local sf = create("ScrollingFrame", { Size = UDim2.new(1, 0, 1, -(topOffset or 0)), Position = UDim2.fromOffset(0, topOffset or 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = Theme.Accent, ScrollBarImageTransparency = 0.35, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = parent })
  if layout then layout.Parent = sf end
  return sf
end

local previewCard = create("Frame", { Size = UDim2.new(0, CARD_W, 1, -(TOP_Y + 12)), Position = UDim2.new(1, -(CARD_W + 12), 0, TOP_Y), BackgroundColor3 = Theme.Panel, BackgroundTransparency = 0.22, Parent = win }, { corner(14), stroke(Theme.Accent, 1, 0.55), grad(Color3.fromRGB(46, 26, 84), Color3.fromRGB(22, 13, 42), 150) })
local vpBox = create("Frame", { Size = UDim2.new(1, -16, 0, 146), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.18, ClipsDescendants = true, Parent = previewCard }, { corner(11), stroke(Theme.AccentBright, 1, 0.65), grad(Color3.fromRGB(76, 39, 132), Color3.fromRGB(24, 16, 46), 135) })
local viewportFrame = create("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(210, 200, 230), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-1, -1, -1), Parent = vpBox }, { corner(11) })
local vpStatus = create("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "брейнрот\nне выбран", Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Sub, Parent = vpBox })
local pvName = create("TextLabel", { Size = UDim2.new(1, -18, 0, 20), Position = UDim2.fromOffset(10, 160), BackgroundTransparency = 1, Text = "—", Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = previewCard })
local pvRarity = create("TextLabel", { Size = UDim2.new(1, -18, 0, 14), Position = UDim2.fromOffset(10, 180), BackgroundTransparency = 1, Text = "выберите брейнрота", Font = Enum.Font.GothamBlack, TextSize = 11, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = previewCard })
local pvGen = create("TextLabel", { Size = UDim2.new(1, -18, 0, 22), Position = UDim2.fromOffset(10, 196), BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = Theme.Accent2, TextXAlignment = Enum.TextXAlignment.Left, Parent = previewCard })
local pvMutRow = create("Frame", { Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 222), BackgroundTransparency = 1, Parent = previewCard }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }) })
local pvTraitsGrid = create("Frame", { Size = UDim2.new(1, -20, 1, -298), Position = UDim2.fromOffset(10, 248), BackgroundTransparency = 1, ClipsDescendants = true, Parent = previewCard }, { create("UIGridLayout", { CellSize = UDim2.fromOffset(22, 22), CellPadding = UDim2.fromOffset(4, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })
local spawnBtn = create("TextButton", { Size = UDim2.new(1, -16, 0, 40), Position = UDim2.new(0, 8, 1, -48), BackgroundColor3 = Theme.Accent, AutoButtonColor = false, Text = "СПАВН [Q]", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), Parent = previewCard }, { corner(10), stroke(Theme.AccentBright, 1, 0.35), grad(Color3.fromRGB(168, 85, 247), Color3.fromRGB(109, 40, 217), 0) })

local toastLbl = create("TextLabel", { Size = UDim2.fromOffset(340, 34), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, SIDE_W / 2, 1, 16), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.1, Text = "", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, Parent = win, ZIndex = 40 }, { corner(10), stroke(Theme.AccentBright, 1, 0.35) })
local floatOrb = create("ImageButton", { Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0, 16, 0.5, -23), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.15, Visible = false, AutoButtonColor = false, Image = Image, ScaleType = Enum.ScaleType.Fit, Parent = screenGui }, { corner(23), stroke(Theme.AccentBright, 2, 0.2), pad(8), grad(Color3.fromRGB(126, 34, 206), Color3.fromRGB(46, 16, 101), 45) })
makeDraggable(floatOrb, floatOrb)

local State = {
  catalog = nil, animalsById = {}, mutsById = {}, traitsById = {}, sel = { index = nil, mutation = nil, traits = {} },
  animalRows = {}, mutCards = {}, traitCards = {}, rarityPills = {}, rarityFilter = nil, previewToken = 0, previewWorld = nil, previewTracks = {},
  orbit = { base = nil, focus = nil, yaw = 0 }, curTab = 1, toastUntil = 0, hubVisible = true, settingsInGame = false, rebindingTarget = nil, promptsShown = 0, animLock = false, tradeFocused = false, statusFileLbl = nil
}

local function toast(msg, col) toastLbl.Text = msg; toastLbl.TextColor3 = col or Theme.Text; State.toastUntil = os.clock() + 2.6; tween(toastLbl, 0.28, { Position = UDim2.new(0.5, SIDE_W / 2, 1, -48) }, Enum.EasingStyle.Back) end
local function pulseBtn(btn) local orig = btn.Size; tween(btn, 0.08, { Size = UDim2.new(orig.X.Scale, orig.X.Offset - 4, orig.Y.Scale, orig.Y.Offset - 2) }); task.delay(0.08, function() if btn.Parent then tween(btn, 0.16, { Size = orig }, Enum.EasingStyle.Back) end end) end

local PRESETS = { Rainbow = { Color3.fromRGB(255,0,0), Color3.fromRGB(255,200,0), Color3.fromRGB(0,255,80), Color3.fromRGB(0,170,255), Color3.fromRGB(200,0,255) }, Zebra = { Color3.fromRGB(30,30,30), Color3.new(1,1,1), Color3.fromRGB(30,30,30), Color3.new(1,1,1) }, OG = { Color3.fromRGB(255,220,120), Color3.new(1,1,1), Color3.fromRGB(255,180,60) }, YellowRed = { Color3.fromRGB(255,230,0), Color3.fromRGB(255,60,0) }, GreenRed = { Color3.fromRGB(40,220,60), Color3.fromRGB(255,50,50) } }
local function makeSeq(cols) local kps = {}; for i, c in cols do table.insert(kps, ColorSequenceKeypoint.new((i - 1) / math.max(#cols - 1, 1), c)) end; return ColorSequence.new(kps) end
local function applyRarityText(lbl, rarName)
  local r = State.catalog and State.catalog.rarities[rarName]; local oldG = lbl:FindFirstChildOfClass("UIGradient"); if oldG then oldG:Destroy() end
  if r and r.preset and PRESETS[r.preset] then lbl.TextColor3 = Color3.new(1, 1, 1); create("UIGradient", { Color = makeSeq(PRESETS[r.preset]), Parent = lbl })
  else lbl.TextColor3 = r and r.color or Theme.Text; if rarName == "Secret" then lbl.TextColor3 = Color3.fromRGB(210, 205, 225) end end
end
local function calcPreviewGen(a, mut, traits)
  if not a then return 0 end; local m, sleepy = 1, false; if mut and State.mutsById[mut] then m += State.mutsById[mut].modifier end
  for _, t in traits do local td = State.traitsById[t]; if td then if t ~= "Sleepy" then m += td.modifier else sleepy = true end end end
  local v = a.gen * m; if sleepy then v *= 0.5 end; return math.round(v)
end
local function iconImg(img, sz, parent, order) return create("ImageLabel", { Size = UDim2.fromOffset(sz, sz), BackgroundTransparency = 1, Image = img or "", ScaleType = Enum.ScaleType.Fit, LayoutOrder = order or 0, Parent = parent }) end
local function badgeLbl(parent, text, bg, fg, order, border) return create("TextLabel", { Size = UDim2.fromOffset(0, 19), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = bg, Text = text, Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = fg, LayoutOrder = order or 0, Parent = parent }, { corner(6), pad(0, 7), border and stroke(border, 1, 0.2) or nil }) end

local function makeActionBtn(parent, text, w, bg, fg, border)
  local b = create("TextButton", { Size = UDim2.fromOffset(w, 28), BackgroundColor3 = bg or Theme.Panel3, BackgroundTransparency = 0.12, AutoButtonColor = false, Text = text, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = fg or Theme.Text, Parent = parent }, { corner(8), stroke(border or Theme.StrokeSoft, 1, 0.35) })
  local baseBg = b.BackgroundColor3
  addConn(b.MouseEnter:Connect(function() tween(b, 0.14, { BackgroundColor3 = baseBg:Lerp(Color3.new(1, 1, 1), 0.12), BackgroundTransparency = 0.04 }) end))
  addConn(b.MouseLeave:Connect(function() tween(b, 0.14, { BackgroundColor3 = baseBg, BackgroundTransparency = 0.12 }) end))
  return b
end

local function makeSectionHdr(parent, txt, order)
  local l = create("TextLabel", { Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Text = txt, Font = Enum.Font.GothamBlack, TextSize = 10, TextColor3 = Theme.AccentBright, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order or 0, Parent = parent })
  pad(0, 4).Parent = l; return l
end

local function makeGlassToggle(parent, order, title, desc, getter, setter, dotColor)
  local card = create("Frame", { Size = UDim2.new(1, 0, 0, desc and 52 or 40), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = order, Parent = parent }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48) })
  local leftPad = 12
  if dotColor then create("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = dotColor, BorderSizePixel = 0, Parent = card }, { corner(5), stroke(Color3.new(1,1,1), 1, 0.55) }); leftPad = 28 end
  if desc then
    create("TextLabel", { Size = UDim2.new(1, -leftPad - 66, 0, 16), Position = UDim2.fromOffset(leftPad, 8), BackgroundTransparency = 1, Text = title, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
    create("TextLabel", { Size = UDim2.new(1, -leftPad - 66, 0, 22), Position = UDim2.fromOffset(leftPad, 25), BackgroundTransparency = 1, Text = desc, TextWrapped = true, Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = card })
  else
    create("TextLabel", { Size = UDim2.new(1, -leftPad - 66, 1, 0), Position = UDim2.fromOffset(leftPad, 0), BackgroundTransparency = 1, Text = title, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
  end
  local btn = create("TextButton", { Size = UDim2.fromOffset(50, 24), Position = UDim2.new(1, -60, 0.5, -12), BackgroundColor3 = Theme.Panel3, AutoButtonColor = false, Text = "", Parent = card }, { corner(12), stroke(Theme.StrokeSoft, 1, 0.35) })
  local dot = create("Frame", { Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Theme.Sub, Parent = btn }, { corner(9) })
  local function paint(anim) local on = getter(); local d = anim and 0.16 or 0; tween(btn, d, { BackgroundColor3 = on and Theme.Accent or Theme.Panel3 }); tween(dot, d, { Position = UDim2.fromOffset(on and 29 or 3, 3), BackgroundColor3 = on and Color3.new(1,1,1) or Theme.Sub }) end
  paint(false); addConn(btn.MouseButton1Click:Connect(function() setter(not getter()); paint(true) end))
  return { card = card, refresh = function() paint(true) end }
end

local function selectTab(idx)
  State.curTab = idx; local def = tabDefs[idx]
  for i, fr in tabFrames do
    if i == idx then fr.Visible = true; fr.Position = UDim2.fromOffset(SIDE_W + 12, TOP_Y + 12); tween(fr, 0.24, { Position = UDim2.fromOffset(SIDE_W + 12, TOP_Y) })
    else fr.Visible = false end
  end
  previewCard.Visible = def.card; if def.onShow then pcall(def.onShow) end
  headerTitle.Text, headerSub.Text = def.title, def.sub
  for i, tb in tabButtons do
    local act = i == idx
    tween(tb.btn, 0.2, { BackgroundColor3 = act and Color3.fromRGB(92, 46, 168) or Theme.Side, BackgroundTransparency = act and 0.22 or 1 })
    tween(tb.label, 0.2, { TextColor3 = act and Theme.Text or Theme.Sub }); tb.bar.Visible = act
    if act then tb.bar.Size = UDim2.fromOffset(3, 4); tb.bar.Position = UDim2.fromOffset(0, 15); tween(tb.bar, 0.22, { Size = UDim2.fromOffset(3, 18), Position = UDim2.fromOffset(0, 8) }, Enum.EasingStyle.Back) end
  end
end

for i, def in tabDefs do
  local b = create("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Theme.Side, BackgroundTransparency = 1, AutoButtonColor = false, Text = "", LayoutOrder = i, Parent = tabListScroll }, { corner(9) })
  local bar = create("Frame", { Size = UDim2.fromOffset(3, 18), Position = UDim2.fromOffset(0, 7), BackgroundColor3 = Theme.AccentBright, Visible = false, Parent = b }, { corner(2) })
  local lbl = create("TextLabel", { Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(13, 0), BackgroundTransparency = 1, Text = def.title, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b })
  tabButtons[i] = { btn = b, label = lbl, bar = bar }; tabFrames[i] = makeTabFrame(def.card)
  addConn(b.MouseButton1Click:Connect(function() selectTab(i) end))
  addConn(b.MouseEnter:Connect(function() if State.curTab ~= i then tween(b, 0.14, { BackgroundTransparency = 0.55, BackgroundColor3 = Theme.Panel2 }) end end))
  addConn(b.MouseLeave:Connect(function() if State.curTab ~= i then tween(b, 0.14, { BackgroundTransparency = 1 }) end end))
end

local tabBrainrots = tabFrames[1]
local searchBox = create("TextBox", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, PlaceholderText = "Поиск брейнрота...", PlaceholderColor3 = Theme.Sub, Text = "", ClearTextOnFocus = false, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = tabBrainrots }, { corner(9), stroke(Theme.StrokeSoft, 1, 0.4), pad(0, 12) })
local rarityScroll = create("ScrollingFrame", { Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 40), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X, CanvasSize = UDim2.new(), Parent = tabBrainrots }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }) })
local countLbl = create("TextLabel", { Size = UDim2.new(1, 0, 0, 15), Position = UDim2.fromOffset(2, 70), BackgroundTransparency = 1, Text = "", Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = tabBrainrots })

local animalsScroll = makeScroll(tabBrainrots, 88, create("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder })); pad(2, 6, 6, 2).Parent = animalsScroll
local mutScroll = makeScroll(tabFrames[2], 0, create("UIGridLayout", { CellSize = UDim2.fromOffset(88, 84), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder })); pad(2, 4, 8, 2).Parent = mutScroll
local traitScroll = makeScroll(tabFrames[3], 0, create("UIGridLayout", { CellSize = UDim2.fromOffset(88, 84), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder })); pad(2, 4, 8, 2).Parent = traitScroll
local baseScroll = makeScroll(tabFrames[4], 0, create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })); pad(2, 6, 8, 2).Parent = baseScroll
local tradeScroll = makeScroll(tabFrames[5], 0, create("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder })); pad(2, 6, 8, 2).Parent = tradeScroll
local ogScroll = makeScroll(tabFrames[6], 0, create("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder })); pad(2, 6, 8, 2).Parent = ogScroll
local oneChangerScroll = makeScroll(tabFrames[7], 0, create("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder })); pad(2, 6, 8, 2).Parent = oneChangerScroll
local cfgScroll = makeScroll(tabFrames[8], 0, create("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder })); pad(2, 6, 8, 2).Parent = cfgScroll

-- 3D Preview logic
local function clearPreviewModel()
  for _, tk in State.previewTracks do pcall(function() tk:Stop(0); tk:Destroy() end) end
  table.clear(State.previewTracks); if State.previewWorld then pcall(function() State.previewWorld:Destroy() end) end; State.previewWorld = nil
end
local function playPreviewAnim(an, anim) local tk = an:LoadAnimation(anim); tk.Looped = true; tk:Play(0); table.insert(State.previewTracks, tk) end
local function startPreviewAnims(pv)
  pcall(function()
    local aFolder = ReplicatedStorage:FindFirstChild("Animations"); aFolder = aFolder and aFolder:FindFirstChild("Animals")
    local af = aFolder and aFolder:FindFirstChild(pv.index); local idle = af and af:FindFirstChild("Idle"); if not idle then return end
    local model = pv.model; local ac = model:FindFirstChild("AnimationController") or model:FindFirstChildWhichIsA("Humanoid", true)
    if not ac then ac = create("AnimationController", { Parent = model }) end
    local an = ac:FindFirstChildOfClass("Animator") or create("Animator", { Parent = ac }); playPreviewAnim(an, idle)
  end)
  for _, d in pv.model:GetDescendants() do
    local path = d:IsA("Animator") and d:GetAttribute("Animation")
    if type(path) == "string" then pcall(function() local cur = ReplicatedStorage; for seg in string.gmatch(path, "[^%.]+") do cur = cur and cur:FindFirstChild(seg) end; if cur and cur:IsA("Animation") then playPreviewAnim(d, cur) end end) end
  end
end

do
  local orbiting, lastX = false, nil
  addConn(viewportFrame.InputBegan:Connect(function(inp) if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then orbiting, lastX = true, inp.Position end end))
  addConn(UserInputService.InputEnded:Connect(function(inp) if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then orbiting = false end end))
  addConn(UserInputService.InputChanged:Connect(function(inp)
    if orbiting and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) and State.orbit.base then
      local dx = inp.Position.X - lastX.X; lastX = inp.Position; State.orbit.yaw += dx * 0.012
      local cam = viewportFrame.CurrentCamera; if cam then local f = State.orbit.focus; cam.CFrame = CFrame.new(f + (CFrame.Angles(0, -State.orbit.yaw, 0)):VectorToWorldSpace(State.orbit.base.Position - f), f) end
    end
  end))
end

local function onPreviewReady()
  local pv = bus.preview; if not pv or pv.token ~= State.previewToken then return end; clearPreviewModel(); if not State.sel.index then return end
  if pv.err or not pv.world then vpStatus.Text = pv.err or "нет фото"; vpStatus.Visible = true; return end
  vpStatus.Visible = false; local cam = viewportFrame:FindFirstChildOfClass("Camera") or create("Camera", { FieldOfView = 50, Parent = viewportFrame })
  cam.FieldOfView = 50; viewportFrame.CurrentCamera = cam; cam.CFrame = pv.cam; State.orbit.base, State.orbit.focus, State.orbit.yaw = pv.cam, pv.focus, 0
  pv.world.Parent = viewportFrame; State.previewWorld = pv.world; startPreviewAnims(pv)
end

local function refreshPreviewInfo()
  clearKids(pvMutRow); clearKids(pvTraitsGrid)
  local a = State.sel.index and State.animalsById[State.sel.index]
  if not a then
    pvName.Text, pvRarity.Text, pvRarity.TextColor3, pvGen.Text, vpStatus.Text, vpStatus.Visible = "—", "выберите брейнрота", Theme.Sub, "", "брейнрот\nне выбран", true
    local g = pvRarity:FindFirstChildOfClass("UIGradient"); if g then g:Destroy() end
    tween(spawnBtn, 0.2, { BackgroundTransparency = 0.6, TextTransparency = 0.45 }); return
  end
  local mut = State.sel.mutation and State.mutsById[State.sel.mutation]
  pvName.Text, pvRarity.Text = a.display, a.rarity; applyRarityText(pvRarity, a.rarity)
  pvGen.Text = "$" .. fmtShort(calcPreviewGen(a, State.sel.mutation, State.sel.traits)) .. "/s"
  iconImg(mut and mut.icon or Image, 20, pvMutRow, 1)
  create("TextLabel", { Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = mut and mut.display or "Normal", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = mut and mut.color or Theme.Text, LayoutOrder = 2, Parent = pvMutRow })
  for i, tKey in State.sel.traits do local td = State.traitsById[tKey]; if td then iconImg(td.icon, 22, pvTraitsGrid, i) end end
  tween(spawnBtn, 0.2, { BackgroundTransparency = 0, TextTransparency = 0 })
end

local function requestPreview()
  State.previewToken += 1; bus.previewWant = State.previewToken; clearPreviewModel()
  if State.sel.index then vpStatus.Text = "загрузка модели..."; vpStatus.Visible = true end
  bus.cmd:Fire("preview", { token = State.previewToken, index = State.sel.index, mutation = State.sel.mutation, traits = State.sel.traits })
end
local function refreshSelection() refreshPreviewInfo(); requestPreview() end
local function setRowSelected(row, selected)
  tween(row, 0.16, { BackgroundColor3 = selected and Color3.fromRGB(78, 40, 146) or Theme.Panel2, BackgroundTransparency = selected and 0.08 or 0.22 })
  local st = row:FindFirstChildOfClass("UIStroke"); if st then tween(st, 0.16, { Color = selected and Theme.AccentBright or Theme.StrokeSoft, Transparency = selected and 0.15 or 0.5 }) end
end

local function filterAnimals()
  local q, n = string.lower(searchBox.Text or ""), 0
  for _, entry in State.animalRows do
    local show = (q == "" or string.find(entry.search, q, 1, true) ~= nil) and (State.rarityFilter == nil or entry.a.rarity == State.rarityFilter)
    entry.row.Visible = show; if show then n += 1 end
  end
  countLbl.Text = tostring(n) .. " шт." .. (State.rarityFilter and (" • " .. State.rarityFilter) or "")
end
addConn((searchBox:GetPropertyChangedSignal("Text")):Connect(function() if State.catalog then filterAnimals() end end))

local function setRarityFilter(name)
  State.rarityFilter = name
  for _, po in State.rarityPills do local on = po.name == name; tween(po.b, 0.15, { BackgroundColor3 = on and Theme.Accent or Theme.Panel2, BackgroundTransparency = on and 0.05 or 0.22 }) end
  if State.catalog then filterAnimals() end
end

local function styleGridCard(card, selected, col)
  tween(card, 0.16, { BackgroundColor3 = selected and Color3.fromRGB(72, 36, 134) or Theme.Panel2, BackgroundTransparency = selected and 0.1 or 0.22 })
  local st = card:FindFirstChildOfClass("UIStroke"); if st then st.Thickness = selected and 2 or 1; tween(st, 0.16, { Color = selected and (col or Theme.AccentBright) or Theme.StrokeSoft, Transparency = selected and 0.1 or 0.5 }) end
  local chk = card:FindFirstChild("Chk"); if chk then chk.Visible = selected end
end

local function makeGridCard(parent, order, icon, title, col, sub)
  local b = create("TextButton", { Size = UDim2.fromOffset(88, 84), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.22, AutoButtonColor = false, Text = "", LayoutOrder = order, Parent = parent }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.5) })
  create("ImageLabel", { Size = UDim2.fromOffset(36, 36), Position = UDim2.new(0.5, -18, 0, 8), BackgroundTransparency = 1, Image = icon or Image, ScaleType = Enum.ScaleType.Fit, Parent = b })
  create("TextLabel", { Size = UDim2.new(1, -8, 0, 14), Position = UDim2.fromOffset(4, 48), BackgroundTransparency = 1, Text = title, Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = col or Theme.Text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b })
  create("TextLabel", { Size = UDim2.new(1, -8, 0, 12), Position = UDim2.fromOffset(4, 64), BackgroundTransparency = 1, Text = sub or "", Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = Theme.Sub, Parent = b })
  create("Frame", { Name = "Chk", Size = UDim2.fromOffset(14, 14), Position = UDim2.new(1, -19, 0, 5), BackgroundColor3 = Theme.Accent, Visible = false, Parent = b }, { corner(7), create("Frame", { Size = UDim2.fromOffset(6, 6), Position = UDim2.fromOffset(4, 4), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, { corner(3) }) })
  return b
end

local function buildCatalogUI()
  local cat = State.catalog; local pills, seenRar = { { name = nil, label = "Все" } }, {}
  for _, a in cat.animals do if not seenRar[a.rarity] then seenRar[a.rarity] = true; table.insert(pills, { name = a.rarity, label = a.rarity }) end end
  State.rarityPills = {}
  for i, p in pills do
    local pb = create("TextButton", { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = i == 1 and Theme.Accent or Theme.Panel2, BackgroundTransparency = i == 1 and 0.05 or 0.22, AutoButtonColor = false, Text = p.label, Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Theme.Text, LayoutOrder = i, Parent = rarityScroll }, { corner(12), stroke(Theme.StrokeSoft, 1, 0.45), pad(0, 10) })
    State.rarityPills[i] = { b = pb, name = p.name }; addConn(pb.MouseButton1Click:Connect(function() setRarityFilter(p.name) end))
  end

  for i, a in cat.animals do
    local row = create("TextButton", { Name = "R", Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.22, AutoButtonColor = false, Text = "", LayoutOrder = i, Parent = animalsScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.5) })
    local bar = create("Frame", { Size = UDim2.fromOffset(4, 26), Position = UDim2.fromOffset(8, 9), BackgroundColor3 = Color3.new(1, 1, 1), Parent = row }, { corner(2) })
    local rData = cat.rarities[a.rarity]; if rData and rData.preset and PRESETS[rData.preset] then create("UIGradient", { Rotation = 90, Color = makeSeq(PRESETS[rData.preset]), Parent = bar }) else bar.BackgroundColor3 = rData and rData.color or Theme.Sub end
    create("TextLabel", { Size = UDim2.new(1, -116, 0, 18), Position = UDim2.fromOffset(20, 5), BackgroundTransparency = 1, Text = a.display, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
    local rl = create("TextLabel", { Size = UDim2.new(1, -116, 0, 14), Position = UDim2.fromOffset(20, 24), BackgroundTransparency = 1, Text = a.rarity, Font = Enum.Font.GothamBold, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, Parent = row }); applyRarityText(rl, a.rarity)
    create("TextLabel", { Size = UDim2.fromOffset(92, 44), Position = UDim2.new(1, -100, 0, 0), BackgroundTransparency = 1, Text = "$" .. fmtShort(a.gen) .. "/s", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Accent2, TextXAlignment = Enum.TextXAlignment.Right, Parent = row })
    State.animalRows[a.name] = { row = row, a = a, search = string.lower(a.display .. " " .. a.name) }
    addConn(row.MouseEnter:Connect(function() if State.sel.index ~= a.name then tween(row, 0.12, { BackgroundColor3 = Theme.Panel3, BackgroundTransparency = 0.12 }) end end))
    addConn(row.MouseLeave:Connect(function() if State.sel.index ~= a.name then tween(row, 0.12, { BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.22 }) end end))
    addConn(row.MouseButton1Click:Connect(function()
      local prev = State.sel.index
      if prev == a.name then State.sel.index = nil; setRowSelected(row, false)
      else if prev and State.animalRows[prev] then setRowSelected(State.animalRows[prev].row, false) end; State.sel.index = a.name; setRowSelected(row, true) end
      refreshSelection()
    end))
  end

  local noneCard = makeGridCard(mutScroll, 0, Image, "Normal", Theme.Text, "x1"); State.mutCards.__none = noneCard; styleGridCard(noneCard, true)
  addConn(noneCard.MouseButton1Click:Connect(function() if State.sel.mutation and State.mutCards[State.sel.mutation] then styleGridCard(State.mutCards[State.sel.mutation], false) end; State.sel.mutation = nil; styleGridCard(noneCard, true); refreshSelection() end))
  for i, m in cat.mutations do
    State.mutsById[m.key] = m; local card = makeGridCard(mutScroll, i, m.icon ~= "" and m.icon or Image, m.display, m.color, "+" .. tostring(m.modifier) .. "x"); State.mutCards[m.key] = card
    addConn(card.MouseButton1Click:Connect(function()
      local prev = State.sel.mutation; styleGridCard(prev and State.mutCards[prev] or noneCard, false)
      if prev == m.key then State.sel.mutation = nil; styleGridCard(noneCard, true) else State.sel.mutation = m.key; styleGridCard(card, true, m.color) end; refreshSelection()
    end))
  end
  for i, tr in cat.traits do
    State.traitsById[tr.key] = tr; local card = makeGridCard(traitScroll, i, tr.icon, tr.display, tr.color, tr.key == "Sleepy" and "x0.5" or ("+" .. tostring(tr.modifier) .. "x")); State.traitCards[tr.key] = card
    addConn(card.MouseButton1Click:Connect(function()
      local found = table.find(State.sel.traits, tr.key)
      if found then table.remove(State.sel.traits, found); styleGridCard(card, false) else table.insert(State.sel.traits, tr.key); styleGridCard(card, true, tr.color) end; refreshSelection()
    end))
  end
  if State.mutsById.Rainbow and State.mutsById.Rainbow.icon ~= "" then logoImg.Image = State.mutsById.Rainbow.icon; floatOrb.Image = State.mutsById.Rainbow.icon end
end

local function buildBaseTab()
  clearKids(baseScroll); local list = bus.fakesList or {}; tabButtons[4].label.Text = "На базе (" .. #list .. ")"
  local topRow = create("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = 0, Parent = baseScroll })
  create("TextLabel", { Size = UDim2.new(1, -118, 1, 0), BackgroundTransparency = 1, TextWrapped = true, Text = #list == 0 and "Нет визуальных брейнротов на базе." or "Рядом с подиумом: Grab (E) • Sell (F). Встаньте на Claim для сбора.", Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = topRow })
  if #list > 0 then local delAll = makeActionBtn(topRow, "Удалить все", 108, Theme.DangerBg, Theme.Danger, Theme.Danger); delAll.Position = UDim2.new(1, -108, 0, 1); addConn(delAll.MouseButton1Click:Connect(function() bus.cmd:Fire("deleteAll") end)) end
  for i, f in list do
    local card = create("Frame", { Size = UDim2.new(1, 0, 0, 54), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = i, Parent = baseScroll }, { corner(11), stroke(f.oneOfOne and Theme.OneStroke or Theme.StrokeSoft, 1, 0.45) })
    create("TextLabel", { Size = UDim2.fromOffset(38, 38), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = Theme.Panel3, BackgroundTransparency = 0.15, Text = "#" .. f.slot, Font = Enum.Font.GothamBlack, TextSize = 12, TextColor3 = Theme.AccentBright, Parent = card }, { corner(9) })
    create("TextLabel", { Size = UDim2.new(1, -220, 0, 18), Position = UDim2.fromOffset(54, 7), BackgroundTransparency = 1, Text = f.display .. (f.stolen and "  • в руках" or ""), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
    local meta = create("Frame", { Size = UDim2.new(1, -220, 0, 20), Position = UDim2.fromOffset(54, 27), BackgroundTransparency = 1, Parent = card }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }) })
    local rl = create("TextLabel", { Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = f.rarity, Font = Enum.Font.GothamBlack, TextSize = 10, LayoutOrder = 1, Parent = meta }); applyRarityText(rl, f.rarity)
    create("TextLabel", { Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = "$" .. fmtShort(f.gen) .. "/s", Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Theme.Accent2, LayoutOrder = 2, Parent = meta })
    if f.oneOfOne then badgeLbl(meta, "1 OF 1", Theme.OneBg, Theme.OneText, 3) end
    local mut = f.mutation and State.mutsById[f.mutation]; iconImg(mut and mut.icon or Image, 15, meta, 4)
    for ti, tk in f.traits do local td = State.traitsById[tk]; if td then iconImg(td.icon, 15, meta, 10 + ti) end end
    local delBtn = makeActionBtn(card, "Удалить", 82, Theme.DangerBg, Theme.Danger, Theme.Danger); delBtn.Position = UDim2.new(1, -90, 0, 13); addConn(delBtn.MouseButton1Click:Connect(function() bus.cmd:Fire("delete", f.uid) end))
    if not f.stolen and not f.fuse then local grabBtn = makeActionBtn(card, "Взять", 66, Theme.Panel3, Theme.Text, Theme.Accent); grabBtn.Position = UDim2.new(1, -162, 0, 13); addConn(grabBtn.MouseButton1Click:Connect(function() bus.cmd:Fire("grab", f.uid) end))
    elseif f.fuse then badgeLbl(card, "IN FUSE", Color3.fromRGB(0, 70, 130), Color3.fromRGB(150, 210, 255)).Position = UDim2.new(1, -158, 0, 18) end
  end
end

-- Trade tab builder (вкладка 5, с биндом G на Ready/Accept)
local TRADE_STATUS_TEXT = {
  idle = "Нет открытого трейда.", invite_in = "Запрос трейда от @Roblox в углу экрана: примите [G] или отклоните.",
  invite_out = "Запрос отправлен @Roblox, ожидание ответа...", open = "Трейд открыт. Шаг 1: оба нажимают READY. Шаг 2: оба нажимают ACCEPT.", processing = "Processing... трейд завершается."
}
local function syncSimConfig()
  bus.cmd:Fire("simConfig", { chat = config.simChat, botReady = config.simBotReady, botAccept = config.simBotAccept, slotMode = config.simSlotMode, botMax = config.simBotMax, botUsed = config.simBotUsed, playerId = config.simPlayerId, botName = config.simBotName, autoFillPartner = config.simAutoFill, autoFillOffer = config.simAutoOffer ~= false })
end

local buildTradeTab
function buildTradeTab()
  clearKids(tradeScroll); local sim = bus.sim or { state = "idle", partner = {} }; local isOpen = sim.state == "open"; local isActive = isOpen or sim.state == "processing"
  tabButtons[5].label.Text = isOpen and ("Трейд (" .. #sim.partner .. ")") or "Трейд"
  create("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = -4, TextWrapped = true, Text = "Локальная симуляция с аккаунтом @Roblox (не реальный игрок). Видите только вы.", Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = tradeScroll })

  local function optCard(order, title, desc, opts, getter, setter)
    local card = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = order, Parent = tradeScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48), pad(9, 10), create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
    create("TextLabel", { Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, LayoutOrder = 1, Text = title, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
    create("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Text = desc, TextWrapped = true, Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
    local row = create("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 3, Parent = card }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
    for idx, opt in opts do
      local act = getter() == opt[1]; local b = makeActionBtn(row, opt[2], 78, act and Theme.Accent or Theme.Panel3, act and Theme.Text or Theme.Sub, act and Theme.AccentBright or Theme.StrokeSoft); b.LayoutOrder = idx
      addConn(b.MouseButton1Click:Connect(function() if getter() == opt[1] then return end; setter(opt[1]); save(true); syncSimConfig(); buildTradeTab() end))
    end
  end
  local function makeTradeToggleCard(order, title, desc, getter, setter)
    local card = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = order, Parent = tradeScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48), pad(9, 10) })
    create("TextLabel", { Size = UDim2.new(1, -66, 0, 16), BackgroundTransparency = 1, Text = title, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
    create("TextLabel", { Size = UDim2.new(1, -66, 0, 0), Position = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = desc, TextWrapped = true, Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
    local btn = create("TextButton", { Size = UDim2.fromOffset(50, 26), Position = UDim2.new(1, -50, 0.5, -13), BackgroundColor3 = Theme.Panel3, AutoButtonColor = false, Text = "", Parent = card }, { corner(13), stroke(Theme.StrokeSoft, 1, 0.35) })
    local dot = create("Frame", { Size = UDim2.fromOffset(20, 20), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Theme.Sub, Parent = btn }, { corner(10) })
    local function paint() local on = getter(); tween(btn, 0.16, { BackgroundColor3 = on and Theme.Green or Theme.Panel3 }); tween(dot, 0.16, { Position = UDim2.fromOffset(on and 27 or 3, 3), BackgroundColor3 = on and Color3.new(1,1,1) or Theme.Sub }) end
    paint(); addConn(btn.MouseButton1Click:Connect(function() setter(not getter()); paint(); save(true); syncSimConfig() end))
  end

  local botCard = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = -3, Parent = tradeScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48), pad(9, 10), create("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }) })
  local function setBotName(name)
    name = string.sub(string.gsub(tostring(name or ""), "[^%w_]", ""), 1, 20); if name == "" then name = "Roblox" end
    if name == config.simBotName then return false end; config.simBotName = name; save(true); syncSimConfig(); return true
  end
  local nameRow = create("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 0, Parent = botCard })
  create("TextLabel", { Size = UDim2.fromOffset(88, 28), BackgroundTransparency = 1, Text = "Ник бота  @", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = nameRow })
  local botBox = create("TextBox", { Size = UDim2.new(1, -92, 1, 0), Position = UDim2.fromOffset(92, 0), BackgroundColor3 = Theme.Panel3, BackgroundTransparency = 0.15, Text = config.simBotName, PlaceholderText = "Roblox", PlaceholderColor3 = Theme.Sub, ClearTextOnFocus = false, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = nameRow }, { corner(8), stroke(Theme.StrokeSoft, 1, 0.4), pad(0, 9) })
  addConn(botBox.FocusLost:Connect(function() if setBotName(botBox.Text) then task.defer(buildTradeTab) else botBox.Text = config.simBotName end end))

  local quickGrid = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, Parent = botCard }, { create("UIGridLayout", { CellSize = UDim2.fromOffset(102, 26), CellPadding = UDim2.fromOffset(5, 5), SortOrder = Enum.SortOrder.LayoutOrder }) })
  local qPlayers = { "Roblox" }; for _, pl in Players:GetPlayers() do if pl ~= localPlayer then table.insert(qPlayers, pl.Name) end end
  for i, pName in qPlayers do
    local act = config.simBotName == pName; local pb = makeActionBtn(quickGrid, "@" .. pName, 102, act and Theme.Accent or Theme.Panel3, act and Theme.Text or Theme.Sub, act and Theme.AccentBright or Theme.StrokeSoft)
    pb.Size, pb.LayoutOrder, pb.TextTruncate = UDim2.fromOffset(102, 26), i, Enum.TextTruncate.AtEnd
    addConn(pb.MouseButton1Click:Connect(function() if setBotName(pName) then buildTradeTab() end end))
  end

  makeTradeToggleCard(-2, "Авто-ник партнёра", "После настоящего трейда автоматически запоминает ник собеседника и вставляет в Ник бота.", function() return config.simAutoFill ~= false end, function(v) config.simAutoFill = v end)
  makeTradeToggleCard(-1, "Авто-подбор оффера", "После настоящего трейда автоматически выбирает последний брейнрот собеседника (с мутацией и трейтами) для спавна.", function() return config.simAutoOffer ~= false end, function(v) config.simAutoOffer = v end)

  local stCard = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = 1, Parent = tradeScroll }, { corner(11), stroke(isActive and Theme.Green or Theme.StrokeSoft, 1, 0.4), pad(9, 10), create("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }) })
  local stText = TRADE_STATUS_TEXT[sim.state] or sim.state
  if isOpen then stText ..= ("\nВы: %s  •  Бот: %s"):format(sim.meAcc and "Confirmed" or sim.meReady and "Ready" or "—", sim.botAcc and "Confirmed" or sim.botReady and "Ready" or "—") end
  create("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, TextWrapped = true, Text = stText, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = isActive and Theme.Green or Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = stCard })
  local stBtns = create("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 2, Parent = stCard }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
  local isIdle = sim.state == "idle"
  local bRecv = makeActionBtn(stBtns, "Запрос [R]", 94, isIdle and Theme.Accent or Theme.Panel3, isIdle and Theme.Text or Theme.Sub, isIdle and Theme.AccentBright or Theme.StrokeSoft)
  addConn(bRecv.MouseButton1Click:Connect(function() if isIdle then bus.cmd:Fire("simReceiveInvite") end end))
  local bSend = makeActionBtn(stBtns, "Отпр. инвайт", 96, Theme.Panel3, isIdle and Theme.Text or Theme.Sub, isIdle and Theme.Accent or Theme.StrokeSoft)
  addConn(bSend.MouseButton1Click:Connect(function() if isIdle then bus.cmd:Fire("simSendInvite") end end))
  if sim.state == "invite_in" then local bAcc = makeActionBtn(stBtns, "Принять [G]", 94, Theme.Green, Color3.fromRGB(6, 32, 24), Theme.Green); addConn(bAcc.MouseButton1Click:Connect(function() bus.cmd:Fire("simAcceptInvite") end)) end
  if not isIdle and sim.state ~= "processing" then local bCan = makeActionBtn(stBtns, "Отмена", 76, Theme.DangerBg, Theme.Danger, Theme.Danger); addConn(bCan.MouseButton1Click:Connect(function() bus.cmd:Fire("simCancel") end)) end

  optCard(2, "Его Ready", "Авто: нажмёт Ready через 1-2с после вас. Вручную: по кнопке \"Бот: Ready [G]\" или клавише G.", { { "auto", "Авто" }, { "manual", "Вручную" } }, function() return config.simBotReady end, function(v) config.simBotReady = v end)
  optCard(3, "Его Accept", "Авто: примет через 1-2с после вас. Вручную: по кнопке \"Бот: Accept [G]\" или клавише G.", { { "auto", "Авто" }, { "manual", "Вручную" } }, function() return config.simBotAccept end, function(v) config.simBotAccept = v end)

  if isOpen then
    local mRow = create("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 4, Parent = tradeScroll }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
    local canR, canA = sim.timerOk and not sim.botReady and not sim.allReady, sim.allReady and not sim.botAcc
    local bBR = makeActionBtn(mRow, "Бот: Ready [G]", 124, canR and Theme.Green or Theme.Panel3, canR and Color3.fromRGB(6, 32, 24) or Theme.Sub, canR and Theme.Green or Theme.StrokeSoft)
    addConn(bBR.MouseButton1Click:Connect(function() bus.cmd:Fire("simBot", "ready") end))
    local bBA = makeActionBtn(mRow, "Бот: Accept [G]", 124, canA and Theme.Green or Theme.Panel3, canA and Color3.fromRGB(6, 32, 24) or Theme.Sub, canA and Theme.Green or Theme.StrokeSoft)
    addConn(bBA.MouseButton1Click:Connect(function() bus.cmd:Fire("simBot", "accept") end))
  end

  optCard(5, "Чат трейда", "Выкл = как в игре. Фразы = готовые кнопки. Свободный = ввод текста.", { { "off", "Выкл" }, { "presets", "Фразы" }, { "free", "Свободный" } }, function() return config.simChat end, function(v) config.simChat = v end)

  if isActive and config.simChat ~= "off" then
    local chatCard = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = 6, Parent = tradeScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48), pad(9, 10), create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
    create("TextLabel", { Size = UDim2.new(1, 0, 0, 15), BackgroundTransparency = 1, LayoutOrder = 0, Text = "Сообщение от @Roblox в чат", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = chatCard })
    local inpRow = create("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 1, Parent = chatCard })
    local cBox = create("TextBox", { Size = UDim2.new(1, -86, 1, 0), BackgroundColor3 = Theme.Panel3, BackgroundTransparency = 0.15, PlaceholderText = "написать от его имени...", PlaceholderColor3 = Theme.Sub, Text = "", ClearTextOnFocus = false, Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = inpRow }, { corner(8), stroke(Theme.StrokeSoft, 1, 0.4), pad(0, 9) })
    local cSend = makeActionBtn(inpRow, "Отправить", 80, Theme.Accent, Theme.Text, Theme.AccentBright); cSend.Position = UDim2.new(1, -80, 0, 0)
    local function sendMsg() if cBox.Text ~= "" then bus.cmd:Fire("simChatAs", cBox.Text); cBox.Text = "" end end
    addConn(cSend.MouseButton1Click:Connect(sendMsg)); addConn(cBox.FocusLost:Connect(function(enter) if enter then sendMsg() end; if State.tradeFocused then State.tradeFocused = false; task.defer(buildTradeTab) end end))
    local pGrid = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = chatCard }, { create("UIGridLayout", { CellSize = UDim2.fromOffset(96, 26), CellPadding = UDim2.fromOffset(5, 5), SortOrder = Enum.SortOrder.LayoutOrder }) })
    for idx, txt in sim.presets or {} do
      local clean = string.gsub(txt, "^[^%w]+", ""); local pb = makeActionBtn(pGrid, clean ~= "" and clean or txt, 96, Theme.Panel3, Theme.Text); pb.Size, pb.LayoutOrder = UDim2.fromOffset(96, 26), idx
      addConn(pb.MouseButton1Click:Connect(function() bus.cmd:Fire("simChatAs", txt) end))
    end
  end

  local offerCard = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = 7, Parent = tradeScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48), pad(9, 10), create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
  local selA, selM = State.sel.index and State.animalsById[State.sel.index], State.sel.mutation and State.mutsById[State.sel.mutation]
  create("TextLabel", { Size = UDim2.new(1, 0, 0, 17), BackgroundTransparency = 1, LayoutOrder = 1, Text = selA and selA.display or "Выберите брейнрота во вкладке Брейнроты", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = selA and Theme.Text or Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = offerCard })
  if selA then
    local infoRow = create("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, LayoutOrder = 2, Parent = offerCard }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }) })
    iconImg(selM and selM.icon or Image, 15, infoRow, 1); badgeLbl(infoRow, selM and selM.display or "Normal", Theme.Panel3, Theme.Text, 2)
    for ti, tk in State.sel.traits do local td = State.traitsById[tk]; if td then iconImg(td.icon, 15, infoRow, 10 + ti) end end
    create("TextLabel", { Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = "$" .. fmtShort(calcPreviewGen(selA, State.sel.mutation, State.sel.traits)) .. "/s", Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Theme.Accent2, LayoutOrder = 50, Parent = infoRow })
  end
  local canAdd = isOpen and selA ~= nil and not sim.allReady
  local addBtn = makeActionBtn(offerCard, "В его оффер", 140, canAdd and Theme.Green or Theme.Panel3, canAdd and Color3.fromRGB(6, 32, 24) or Theme.Sub, canAdd and Theme.Green or Theme.StrokeSoft); addBtn.LayoutOrder = 3
  addConn(addBtn.MouseButton1Click:Connect(function()
    if not isOpen then toast("сначала откройте трейд с @Roblox", Theme.Danger) return end
    if not State.sel.index then toast("сначала выберите брейнрота", Theme.Danger) return end
    bus.cmd:Fire("simAddPartner", { index = State.sel.index, mutation = State.sel.mutation, traits = table.clone(State.sel.traits) })
  end))

  if #sim.partner > 0 then create("TextLabel", { Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, LayoutOrder = 8, Text = "Предложение @Roblox", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = tradeScroll }) end
  for i, p in sim.partner do
    local pRow = create("Frame", { Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = 10 + i, Parent = tradeScroll }, { corner(10), stroke(Theme.StrokeSoft, 1, 0.45) })
    local pm = p.mutation and State.mutsById[p.mutation]; iconImg(pm and pm.icon or Image, 22, pRow).Position = UDim2.fromOffset(9, 10)
    create("TextLabel", { Size = UDim2.new(1, -120, 1, 0), Position = UDim2.fromOffset(38, 0), BackgroundTransparency = 1, Text = p.display .. (#p.traits > 0 and ("  •  " .. #p.traits .. " trait" .. (#p.traits > 1 and "s" or "")) or ""), Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = pRow })
    if isOpen and not sim.allReady then local rem = makeActionBtn(pRow, "Убрать", 70, Theme.DangerBg, Theme.Danger, Theme.Danger); rem.Position = UDim2.new(1, -78, 0, 7); addConn(rem.MouseButton1Click:Connect(function() bus.cmd:Fire("simRemovePartner", p.key) end)) end
  end

  local other = sim.other or {}
  optCard(1000, "Слоты его базы", "Бот = задаёте сами. Игрок = база игрока на сервере. Последний = из прошлого реального трейда.", { { "bot", "Бот" }, { "player", "Игрок" }, { "last", "Последний" } }, function() return config.simSlotMode end, function(v) config.simSlotMode = v; if v == "player" then bus.cmd:Fire("simPlayers") end end)

  local slotCard = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = 1001, Parent = tradeScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48), pad(9, 10), create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
  local function slotLbl(ord, txt, col) return create("TextLabel", { Size = UDim2.new(1, 0, 0, 15), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = ord, Text = txt, TextWrapped = true, Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = col or Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = slotCard }) end
  if isOpen and other.maxSlots then slotLbl(0, ("Сейчас: у него %d брейнрот(ов) на базе из %d слотов%s"):format(other.used or 0, other.maxSlots, other.source and (" (база @" .. other.source .. ")") or ""), Theme.Text) end
  if config.simSlotMode == "bot" then
    local numRow = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, Parent = slotCard }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), Wraps = true, SortOrder = Enum.SortOrder.LayoutOrder }) })
    local function numField(ord, label, getter, setter)
      local boxWrap = create("Frame", { Size = UDim2.fromOffset(138, 28), BackgroundTransparency = 1, LayoutOrder = ord, Parent = numRow })
      create("TextLabel", { Size = UDim2.fromOffset(82, 28), BackgroundTransparency = 1, Text = label, Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = boxWrap })
      local tb = create("TextBox", { Size = UDim2.fromOffset(52, 28), Position = UDim2.fromOffset(84, 0), BackgroundColor3 = Theme.Panel3, BackgroundTransparency = 0.15, Text = tostring(getter()), ClearTextOnFocus = false, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, Parent = boxWrap }, { corner(7), stroke(Theme.StrokeSoft, 1, 0.4) })
      addConn(tb.FocusLost:Connect(function() local num = tonumber(tb.Text); if num then setter(math.floor(num)); save(true); syncSimConfig() end; tb.Text = tostring(getter()); if State.tradeFocused then State.tradeFocused = false; task.defer(buildTradeTab) end end))
    end
    numField(1, "Всего слотов", function() return config.simBotMax end, function(val) config.simBotMax = math.clamp(val, 1, 100); config.simBotUsed = math.min(config.simBotUsed, config.simBotMax) end)
    numField(2, "Его брейнроты", function() return config.simBotUsed end, function(val) config.simBotUsed = math.clamp(val, 0, config.simBotMax) end)
  elseif config.simSlotMode == "player" then
    local pList = bus.simPlayers or {}; if #pList == 0 then slotLbl(1, "Нет игроков с загруженной базой (нажмите Обновить).") end
    local pGrid = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = slotCard }, { create("UIGridLayout", { CellSize = UDim2.fromOffset(140, 28), CellPadding = UDim2.fromOffset(5, 5), SortOrder = Enum.SortOrder.LayoutOrder }) })
    for idx, pl in pList do
      local act = config.simPlayerId == pl.id; local pb = makeActionBtn(pGrid, ("@%s  %d/%d"):format(pl.name, pl.used, pl.max), 140, act and Theme.Accent or Theme.Panel3, act and Theme.Text or Theme.Sub, act and Theme.AccentBright or Theme.StrokeSoft)
      pb.LayoutOrder, pb.TextTruncate = idx, Enum.TextTruncate.AtEnd
      addConn(pb.MouseButton1Click:Connect(function() config.simPlayerId = pl.id; save(true); syncSimConfig(); buildTradeTab() end))
    end
    local refBtn = makeActionBtn(slotCard, "Обновить", 110, Theme.Panel3, Theme.Text); refBtn.LayoutOrder = 3; addConn(refBtn.MouseButton1Click:Connect(function() bus.cmd:Fire("simPlayers") end))
  else
    local lr = sim.lastReal; slotLbl(1, lr and ("Последний реал. трейд: @%s, база %d/%d"):format(lr.name, lr.maxSlots - lr.emptySlots, lr.maxSlots) or "Реальных трейдов ещё не было: проведите трейд, и его база сохранится здесь.")
  end

  local histCard = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = 3000, Parent = tradeScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48), pad(9, 10), create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
  create("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, TextWrapped = true, Text = ("История: %d симул. трейд(ов). Отображаются в Trade > History по дате и сохраняются."):format(sim.histCount or 0), Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = histCard })
  if (sim.histCount or 0) > 0 then local clrBtn = makeActionBtn(histCard, "Очистить", 104, Theme.DangerBg, Theme.Danger, Theme.Danger); clrBtn.LayoutOrder = 2; addConn(clrBtn.MouseButton1Click:Connect(function() bus.cmd:Fire("simClearHistory") end)) end
end
tabDefs[5].onShow = buildTradeTab

local function applyAutoFillBrainrot(data)
  if not (State.catalog and type(data) == "table" and type(data.index) == "string") then return end
  local a = State.animalsById[data.index]; if not a then return end
  setRarityFilter(nil); local prevIdx = State.sel.index; if prevIdx and State.animalRows[prevIdx] then setRowSelected(State.animalRows[prevIdx].row, false) end
  State.sel.index = data.index; if State.animalRows[data.index] then setRowSelected(State.animalRows[data.index].row, true) end
  searchBox.Text = a.display; animalsScroll.CanvasPosition = Vector2.new(0, 0)
  local prevMut = State.sel.mutation; local prevMutCard = prevMut and State.mutCards[prevMut] or State.mutCards.__none; if prevMutCard then styleGridCard(prevMutCard, false) end
  local newMut = (type(data.mutation) == "string" and State.mutsById[data.mutation]) and data.mutation or nil; State.sel.mutation = newMut
  if newMut and State.mutCards[newMut] then styleGridCard(State.mutCards[newMut], true, State.mutsById[newMut].color) elseif State.mutCards.__none then styleGridCard(State.mutCards.__none, true) end
  for _, oldTk in State.sel.traits do if State.traitCards[oldTk] then styleGridCard(State.traitCards[oldTk], false) end end; table.clear(State.sel.traits)
  if type(data.traits) == "table" then for _, tk in data.traits do local td = State.traitsById[tk]; if td and not table.find(State.sel.traits, tk) then table.insert(State.sel.traits, tk); if State.traitCards[tk] then styleGridCard(State.traitCards[tk], true, td.color) end end end end
  refreshSelection()
  local tb = UserInputService:GetFocusedTextBox(); if not (tb and tb:IsDescendantOf(tabFrames[5])) then pcall(buildTradeTab) end
  toast("Авто-подбор: " .. a.display, Theme.Accent2)
end

-- ============================================================
-- Вкладка 6: Visual OG (всё блоками в одной вкладке)
-- ============================================================
local OG = {}
do
  local originalStates, originalPriceStates, watchedLabels = {}, {}, {}
  local isMasterEnabled, luckyBlockOnly = config.ogEnabled == true, config.ogLuckyOnly == true
  local customPriceNumber, customPriceUnit, ogAlive = tostring(config.ogPriceNumber or ""), config.ogPriceUnit or "M", true
  local richGold, darkGold, blackBand = Color3.fromRGB(255, 215, 0), Color3.fromRGB(130, 100, 0), Color3.fromRGB(20, 20, 20)

  local function isPartOfLuckyBlock(obj)
    local current = obj.Parent
    for _ = 1, 4 do
      if not current then break end
      for _, sibling in pairs(current:GetChildren()) do
        if sibling ~= obj and sibling:IsA("TextLabel") and sibling.Text:find("Lucky Block") then return true end
        for _, grandchild in pairs(sibling:GetChildren()) do if grandchild:IsA("TextLabel") and grandchild.Text:find("Lucky Block") then return true end end
      end
      current = current.Parent
    end; return false
  end
  local function findLuckyBlockPriceLabels()
    local results = {}
    for _, obj in pairs(workspace:GetDescendants()) do
      if obj:IsA("TextLabel") and obj.Text:find("Lucky Block") and obj.Parent then
        for _, sibling in pairs(obj.Parent:GetChildren()) do
          if sibling ~= obj and sibling:IsA("TextLabel") and sibling.Text:match("^%$") then table.insert(results, sibling) end
          for _, gc in pairs(sibling:GetChildren()) do if gc:IsA("TextLabel") and gc.Text:match("^%$") then table.insert(results, gc) end end
        end
      end
    end; return results
  end
  local function applyCustomPrice()
    if not isMasterEnabled or customPriceNumber == "" or not tonumber(customPriceNumber) then return end
    local priceText = "$" .. customPriceNumber .. customPriceUnit
    for _, label in pairs(findLuckyBlockPriceLabels()) do
      if label and label.Parent then if not originalPriceStates[label] then originalPriceStates[label] = label.Text end; label.Text = priceText end
    end
  end
  local function revertCustomPrices()
    for label, orig in pairs(originalPriceStates) do if label and label.Parent then label.Text = orig end end; table.clear(originalPriceStates)
  end
  local function getOGSequence(shift)
    local kps, cycle = {}, 0.85
    for i = 0, 15 do
      local x = i / 15; local ph = ((x - shift) % cycle) / cycle; local c
      if ph < 0.05 then c = richGold elseif ph < 0.15 then c = richGold:Lerp(darkGold, (ph - 0.05) / 0.10) elseif ph < 0.25 then c = darkGold:Lerp(blackBand, (ph - 0.15) / 0.10)
      elseif ph < 0.50 then c = blackBand elseif ph < 0.60 then c = blackBand:Lerp(darkGold, (ph - 0.50) / 0.10) elseif ph < 0.70 then c = darkGold:Lerp(richGold, (ph - 0.60) / 0.10) else c = richGold end
      table.insert(kps, ColorSequenceKeypoint.new(x, c))
    end; return ColorSequence.new(kps)
  end
  local function applyOG()
    if not isMasterEnabled then return end
    for _, obj in pairs(workspace:GetDescendants()) do
      if obj:IsA("TextLabel") then
        local raw = originalStates[obj] and originalStates[obj].OriginalText or obj.Text
        if config.ogRarities[raw] and (not luckyBlockOnly or isPartOfLuckyBlock(obj)) then
          if not originalStates[obj] then
            originalStates[obj] = { OriginalText = obj.Text, TextColor3 = obj.TextColor3, TextStrokeTransparency = obj.TextStrokeTransparency, TextStrokeColor3 = obj.TextStrokeColor3, OriginalGradients = {}, OriginalStrokes = {} }
          end
          obj.Text, obj.TextColor3, obj.TextStrokeTransparency, watchedLabels[obj] = "OG", Color3.new(1, 1, 1), 1, true
        end
      end
    end
  end
  local function revertObj(obj, st)
    watchedLabels[obj] = nil; obj.Text, obj.TextColor3, obj.TextStrokeTransparency, obj.TextStrokeColor3 = st.OriginalText, st.TextColor3, st.TextStrokeTransparency, st.TextStrokeColor3
    if st.CreatedGradient then st.CreatedGradient:Destroy() end; if st.CreatedStroke then st.CreatedStroke:Destroy() end
    for _, g in ipairs(st.OriginalGradients) do if g then pcall(function() g.Parent = obj end) end end
    for _, s in ipairs(st.OriginalStrokes) do if s then pcall(function() s.Parent = obj end) end end
  end
  local function revertSpecific(r) for obj, st in pairs(originalStates) do if st.OriginalText == r then if obj and obj.Parent then revertObj(obj, st) end; originalStates[obj] = nil end end end
  local function revertAll() for obj, st in pairs(originalStates) do if obj and obj.Parent then revertObj(obj, st) end end; table.clear(originalStates); table.clear(watchedLabels) end
  local function revertNonLuckyBlocks() for obj, st in pairs(originalStates) do if obj and obj.Parent then if not isPartOfLuckyBlock(obj) then revertObj(obj, st); originalStates[obj] = nil end else watchedLabels[obj], originalStates[obj] = nil, nil end end end

  local masterToggleUI, masterKeyBtn
  function OG.SetMaster(v, skipSave)
    isMasterEnabled, config.ogEnabled = v, v
    if v then applyOG(); applyCustomPrice() else revertAll(); revertCustomPrices() end
    if masterToggleUI then masterToggleUI.refresh() end
    if not skipSave then save(true) end
  end
  function OG.RefreshKeyBtn() if masterKeyBtn then masterKeyBtn.Text = State.rebindingTarget == "OG" and "нажмите..." or config.ogMasterKey end end
  function OG.Unload() ogAlive, isMasterEnabled = false, false; revertAll(); revertCustomPrices(); pcall(function() RunService:UnbindFromRenderStep("OGVisual") end) end

  local lo = 0; local function nextLO() lo += 1 return lo end
  makeSectionHdr(ogScroll, "Управление", nextLO())
  masterToggleUI = makeGlassToggle(ogScroll, nextLO(), "Master Switch", "Включает / выключает визуальный эффект OG на базах", function() return isMasterEnabled end, function(v) OG.SetMaster(v) end)
  makeGlassToggle(ogScroll, nextLO(), "Только Lucky Block", "Применять OG только к Lucky Block", function() return luckyBlockOnly end, function(v)
    luckyBlockOnly, config.ogLuckyOnly = v, v; if v then if isMasterEnabled then revertNonLuckyBlocks() end else if isMasterEnabled then applyOG() end end; save(true)
  end)
  do
    local keyCard = create("Frame", { Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = nextLO(), Parent = ogScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48) })
    create("TextLabel", { Size = UDim2.new(1, -130, 0, 16), Position = UDim2.fromOffset(12, 7), BackgroundTransparency = 1, Text = "Клавиша Master Switch", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = keyCard })
    create("TextLabel", { Size = UDim2.new(1, -130, 0, 14), Position = UDim2.fromOffset(12, 25), BackgroundTransparency = 1, Text = "Быстро включает и выключает эффект OG.", Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = keyCard })
    masterKeyBtn = makeActionBtn(keyCard, config.ogMasterKey, 102, Theme.Panel3, Theme.Text, Theme.Accent); masterKeyBtn.Position = UDim2.new(1, -114, 0.5, -14)
    addConn(masterKeyBtn.MouseButton1Click:Connect(function() State.rebindingTarget = "OG"; OG.RefreshKeyBtn() end))
  end

  makeSectionHdr(ogScroll, "Цена Lucky Block", nextLO())
  do
    local pCard = create("Frame", { Size = UDim2.new(1, 0, 0, 92), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = nextLO(), Parent = ogScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48) })
    create("TextLabel", { Size = UDim2.new(1, -24, 0, 16), Position = UDim2.fromOffset(12, 8), BackgroundTransparency = 1, Text = "Подмена цены", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = pCard })
    create("TextLabel", { Size = UDim2.new(1, -24, 0, 14), Position = UDim2.fromOffset(12, 25), BackgroundTransparency = 1, Text = "Оставьте пустым, чтобы не менять цену", Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = pCard })
    local priceBox = create("TextBox", { Position = UDim2.fromOffset(12, 48), Size = UDim2.new(1, -156, 0, 32), BackgroundColor3 = Theme.Panel3, BackgroundTransparency = 0.15, PlaceholderText = "напр. 2.5", PlaceholderColor3 = Theme.Sub, Text = customPriceNumber, TextColor3 = Theme.Text, Font = Enum.Font.GothamBold, TextSize = 12, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, Parent = pCard }, { corner(8), stroke(Theme.StrokeSoft, 1, 0.4), pad(0, 10) })
    local seg = create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 48), Size = UDim2.fromOffset(124, 32), BackgroundColor3 = Theme.Panel3, BackgroundTransparency = 0.2, Parent = pCard }, { corner(8), stroke(Theme.StrokeSoft, 1, 0.45) })
    local units, segHi, segBtns = { "M", "B", "T" }, create("Frame", { Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1 / 3, -4, 1, -6), BackgroundColor3 = Theme.Accent, Parent = seg }, { corner(6) }), {}
    local function selectUnit(unit, anim)
      customPriceUnit, config.ogPriceUnit = unit, unit; local idx = table.find(units, unit) or 1
      tween(segHi, anim and 0.22 or 0, { Position = UDim2.new((idx - 1) / 3, 2, 0, 3) }, Enum.EasingStyle.Back)
      for u, b in pairs(segBtns) do tween(b, 0.14, { TextColor3 = (u == unit) and Theme.Text or Theme.Sub }) end
    end
    for i, u in ipairs(units) do
      local ub = create("TextButton", { Position = UDim2.new((i - 1) / 3, 0, 0, 0), Size = UDim2.new(1 / 3, 0, 1, 0), BackgroundTransparency = 1, Text = u, TextColor3 = Theme.Sub, Font = Enum.Font.GothamBlack, TextSize = 12, ZIndex = 2, Parent = seg })
      segBtns[u] = ub; addConn(ub.MouseButton1Click:Connect(function() selectUnit(u, true); if isMasterEnabled then revertCustomPrices(); applyCustomPrice() end; save(true) end))
    end
    selectUnit(customPriceUnit, false)
    addConn(priceBox.FocusLost:Connect(function()
      local inp = priceBox.Text:gsub("%s+", ""); if inp == "" or tonumber(inp) then customPriceNumber, config.ogPriceNumber = inp, inp; if isMasterEnabled then revertCustomPrices(); applyCustomPrice() end; save(true) else toast("Некорректное число", Theme.Danger) end
    end))
  end

  makeSectionHdr(ogScroll, "Редкости (замена на OG)", nextLO())
  for _, data in ipairs({ { "Common", Color3.fromRGB(205,205,215) }, { "Rare", Color3.fromRGB(90,170,255) }, { "Epic", Color3.fromRGB(190,100,255) }, { "Legendary", Color3.fromRGB(255,205,70) }, { "Mythic", Color3.fromRGB(255,90,100) }, { "Brainrot God", Color3.fromRGB(255,110,210) }, { "Secret", Color3.fromRGB(240,240,255) } }) do
    local rarName, dotCol = data[1], data[2]
    makeGlassToggle(ogScroll, nextLO(), rarName, nil, function() return config.ogRarities[rarName] ~= false end, function(v)
      config.ogRarities[rarName] = v; if v then applyOG() else revertSpecific(rarName) end; save(true)
    end, dotCol)
  end

  local function cacheOriginal(tbl, item) for _, x in ipairs(tbl) do if x == item then return end end; table.insert(tbl, item) end
  pcall(function() RunService:UnbindFromRenderStep("OGVisual") end)
  RunService:BindToRenderStep("OGVisual", Enum.RenderPriority.Last.Value + 100, function()
    if not ogAlive or not isMasterEnabled then return end
    local seq = getOGSequence((os.clock() * 0.4) % 0.85)
    for obj in pairs(watchedLabels) do
      if obj and obj.Parent then
        obj.TextColor3, obj.TextStrokeTransparency = Color3.new(1, 1, 1), 1
        local st = originalStates[obj]
        if st then
          for _, child in pairs(obj:GetChildren()) do
            if child:IsA("UIGradient") and child.Name ~= "OGCreated" then cacheOriginal(st.OriginalGradients, child); child.Parent = nil
            elseif child:IsA("UIStroke") and child.Name ~= "OGCreatedStroke" then cacheOriginal(st.OriginalStrokes, child); child.Parent = nil end
          end
          if st.CreatedGradient and st.CreatedGradient.Parent then st.CreatedGradient.Color, st.CreatedGradient.Rotation = seq, 90
          else local g = Instance.new("UIGradient"); g.Name, g.Rotation, g.Color, g.Parent = "OGCreated", 90, seq, obj; st.CreatedGradient = g end
          if st.CreatedStroke and st.CreatedStroke.Parent then st.CreatedStroke.ApplyStrokeMode, st.CreatedStroke.LineJoinMode, st.CreatedStroke.Color, st.CreatedStroke.Thickness, st.CreatedStroke.Transparency = Enum.ApplyStrokeMode.Contextual, Enum.LineJoinMode.Round, Color3.new(0,0,0), 3.0, 0.15
          else local s = Instance.new("UIStroke"); s.Name, s.ApplyStrokeMode, s.LineJoinMode, s.Color, s.Thickness, s.Transparency, s.Parent = "OGCreatedStroke", Enum.ApplyStrokeMode.Contextual, Enum.LineJoinMode.Round, Color3.new(0,0,0), 3.0, 0.15, obj; st.CreatedStroke = s end
        end
      end
    end
  end)

  task.spawn(function() if isMasterEnabled then applyOG(); applyCustomPrice() end; while ogAlive do task.wait(2); if not ogAlive then break end; if isMasterEnabled then applyOG(); applyCustomPrice() end end end)
end

-- ============================================================
-- Вкладка 7: 1 OF 1 Changer (фикс визуальных брейнротов + без подвкладок)
-- ============================================================
local OneChanger = {}
do
  local pending, applied, searchText = {}, {}, ""
  if config.oneSaveSelection ~= false and type(config.oneApplied) == "table" then
    for k, val in pairs(config.oneApplied) do if val == true then pending[k], applied[k] = true, true end end
  end
  env.__GranpaHUBApplied, env.__GranpaHUBUnloaded = applied, false

  if not env.__GranpaHUBHooksInstalled then
    env.__GranpaHUBHooksInstalled = true
    local SharedFolder = ReplicatedStorage:FindFirstChild("Shared"); local BCMod = SharedFolder and SharedFolder:FindFirstChild("BrainrotCard"); local BC = BCMod and select(2, pcall(require, BCMod))
    local CtrlsFolder = ReplicatedStorage:FindFirstChild("Controllers"); local AOCMod = CtrlsFolder and CtrlsFolder:FindFirstChild("AnimalOverheadController"); local AOC = AOCMod and select(2, pcall(require, AOCMod))

    if type(AOC) == "table" and AOC.Populate and hookfunction then
      local origPopulate; origPopulate = hookfunction(AOC.Populate, function(p2, p3)
        pcall(function() return origPopulate(p2, p3) end); if env.__GranpaHUBUnloaded then return end
        pcall(function()
          local map = env.__GranpaHUBApplied
          if map and p3 and p3.Overhead then
            local banner, dn = p3.Overhead:FindFirstChild("1OF1Banner"), p3.Overhead:FindFirstChild("DisplayName")
            if banner and dn and map[dn.Text] ~= nil then
              if banner:GetAttribute("GranpaHUBOriginalVisible") == nil then banner:SetAttribute("GranpaHUBOriginalVisible", banner.Visible) end
              banner:SetAttribute("GranpaHUBForced", true); banner.Visible = map[dn.Text] == true
            end
          end
        end)
      end)
    end
    if type(BC) == "table" and BC.ObserveOneOfOne and hookfunction then
      local origObserve; origObserve = hookfunction(BC.ObserveOneOfOne, function(p4, p5)
        return origObserve(p4, function(p6)
          pcall(function()
            local map = env.__GranpaHUBApplied
            if env.__GranpaHUBUnloaded or not (map and p4 and map[p4.Index]) then p5(p6); return end
            p5(true)
          end)
        end)
      end)
    end
  end

  local function applyBannerState(banner, dnText)
    if not env.__GranpaHUBUnloaded and applied[dnText] ~= nil then
      if banner:GetAttribute("GranpaHUBOriginalVisible") == nil then banner:SetAttribute("GranpaHUBOriginalVisible", banner.Visible) end
      banner:SetAttribute("GranpaHUBForced", true); banner.Visible = applied[dnText] == true
    elseif banner:GetAttribute("GranpaHUBForced") == true then
      banner.Visible = (banner:GetAttribute("GranpaHUBOriginalVisible") == true); banner:SetAttribute("GranpaHUBForced", nil)
    end
  end

  local function updateOneBanners()
    for _, desc in pairs(workspace:GetDescendants()) do
      if desc.Name == "1OF1Banner" and desc.Parent then
        local dn = desc.Parent:FindFirstChild("DisplayName")
        if dn and dn:IsA("TextLabel") then applyBannerState(desc, dn.Text) end
      end
    end
  end

  -- Синхронизация 1 OF 1 для заспавненных визуальных брейнротов
  local function syncVisualOneOfOne(forceReset)
    if not bus.ready then return end
    for _, f in ipairs(bus.fakesList or {}) do
      local want = (not forceReset) and (applied[f.index] == true or applied[f.display] == true)
      if want and f.oneMode ~= "on" then
        bus.cmd:Fire("set1of1", { uid = f.uid, mode = "on" })
      elseif (not want) and f.oneMode == "on" then
        bus.cmd:Fire("set1of1", { uid = f.uid, mode = "auto" })
      end
    end
  end

  local function isMyPlot(plot)
    local myName, myDisplay, myId = localPlayer.Name, localPlayer.DisplayName, localPlayer.UserId
    if plot.Name == myName or plot.Name == tostring(myId) then return true end
    for _, attrName in ipairs({ "Owner", "OwnerName", "Player", "OwnerId", "UserId" }) do
      local val = plot:GetAttribute(attrName)
      if val ~= nil and (val == myName or val == myId or tostring(val) == tostring(myId)) then return true end
    end
    for _, obj in ipairs(plot:GetDescendants()) do
      if obj:IsA("ObjectValue") and (obj.Name == "Owner" or obj.Name == "Player") and obj.Value == localPlayer then return true
      elseif obj:IsA("StringValue") and (obj.Name == "Owner" or obj.Name == "OwnerName") and obj.Value == myName then return true
      elseif (obj:IsA("IntValue") or obj:IsA("NumberValue")) and (obj.Name == "OwnerId" or obj.Name == "UserId") and obj.Value == myId then return true
      elseif obj:IsA("TextLabel") and obj.Text and (obj.Text == myName or obj.Text == myDisplay or string.find(obj.Text, myName, 1, true)) then return true end
    end
    return false
  end

  local function getPlotBrainrots()
    local plots = workspace:FindFirstChild("Plots"); local counts, names = {}, {}
    if plots then
      for _, plot in pairs(plots:GetChildren()) do
        if not config.oneOnlyMyPlot or isMyPlot(plot) then
          for _, desc in pairs(plot:GetDescendants()) do
            if desc:IsA("Model") and desc.Name ~= "Baseplate" then
              local hasAnim = false; for _, sub in pairs(desc:GetDescendants()) do if sub:IsA("Animator") then hasAnim = true break end end
              if hasAnim then
                local n = desc.Name; if not counts[n] then counts[n] = 0; table.insert(names, n) end; counts[n] += 1
              end
            end
          end
        end
      end
    end
    -- Гарантируем, что заспавненные визуальные брейнроты тоже всегда видны в списке
    for _, f in ipairs(bus.fakesList or {}) do
      local keyName = f.display or f.index
      if not counts[keyName] and not counts[f.index] then
        counts[keyName] = 1; table.insert(names, keyName)
      end
    end
    table.sort(names)
    local out = {}; for _, n in ipairs(names) do table.insert(out, { name = n, count = counts[n] }) end; return out
  end

  local lo = 0; local function nextLO() lo += 1 return lo end
  makeSectionHdr(oneChangerScroll, "База и поиск", nextLO())
  local filterRow = create("Frame", { Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, LayoutOrder = nextLO(), Parent = oneChangerScroll })
  local plotFilterBtn = makeActionBtn(filterRow, config.oneOnlyMyPlot and "Моя база" or "Все базы", 110, config.oneOnlyMyPlot and Theme.Accent or Theme.Panel3, Theme.Text, config.oneOnlyMyPlot and Theme.AccentBright or Theme.StrokeSoft); plotFilterBtn.Position = UDim2.fromOffset(0, 2)
  local refreshBtn = makeActionBtn(filterRow, "Обновить", 104, Theme.Panel3, Theme.AccentBright, Theme.StrokeSoft); refreshBtn.Position = UDim2.fromOffset(118, 2)
  local searchInp = create("TextBox", { Size = UDim2.new(1, -230, 0, 28), Position = UDim2.fromOffset(230, 2), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, PlaceholderText = "Поиск брейнрота...", PlaceholderColor3 = Theme.Sub, Text = "", ClearTextOnFocus = false, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = filterRow }, { corner(8), stroke(Theme.StrokeSoft, 1, 0.45), pad(0, 10) })

  makeGlassToggle(oneChangerScroll, nextLO(), "Авто-обновление списка", "Обновляет список при появлении новых брейнротов на базах.", function() return config.oneAutoRefresh ~= false end, function(v) config.oneAutoRefresh = v; save(true) end)
  makeGlassToggle(oneChangerScroll, nextLO(), "Сохранять выбранные", "Запоминает поставленные 1 of 1 в основном конфиге.", function() return config.oneSaveSelection ~= false end, function(v)
    config.oneSaveSelection = v; config.oneApplied = v and table.clone(applied) or {}; save(true)
  end)

  makeSectionHdr(oneChangerScroll, "Брейнроты на базах", nextLO())
  local listBox = create("Frame", { Size = UDim2.new(1, 0, 0, 195), BackgroundColor3 = Theme.Panel, BackgroundTransparency = 0.22, LayoutOrder = nextLO(), Parent = oneChangerScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48), pad(6, 6) })
  local listScroll = makeScroll(listBox, 0, create("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }))
  local statsLbl = create("TextLabel", { Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = nextLO(), Parent = oneChangerScroll })
  local actRow = create("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = nextLO(), Parent = oneChangerScroll }, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })
  local selAllBtn = makeActionBtn(actRow, "Выбрать все", 130, Theme.Panel3, Theme.Text, Theme.StrokeSoft); selAllBtn.Size = UDim2.new(0.5, -4, 0, 28)
  local clrAllBtn = makeActionBtn(actRow, "Снять все", 130, Theme.DangerBg, Theme.Danger, Theme.Danger); clrAllBtn.Size = UDim2.new(0.5, -4, 0, 28)
  local applyOneBtn = create("TextButton", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Theme.Accent, AutoButtonColor = false, Text = "★ Поставить 1 of 1", Font = Enum.Font.GothamBlack, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), LayoutOrder = nextLO(), Parent = oneChangerScroll }, { corner(10), stroke(Theme.AccentBright, 1, 0.3), grad(Color3.fromRGB(168, 85, 247), Color3.fromRGB(109, 40, 217), 0) })
  addConn(applyOneBtn.MouseEnter:Connect(function() tween(applyOneBtn, 0.14, { BackgroundColor3 = Color3.fromRGB(192, 132, 252) }) end))
  addConn(applyOneBtn.MouseLeave:Connect(function() tween(applyOneBtn, 0.14, { BackgroundColor3 = Theme.Accent }) end))

  local function updateStats()
    local items, selN, appN = getPlotBrainrots(), 0, 0
    for _, e in ipairs(items) do if pending[e.name] == true then selN += 1 end; if applied[e.name] == true then appN += 1 end end
    statsLbl.Text = string.format("Всего: %d  •  Выделено: %d  •  1of1: %d", #items, selN, appN)
  end

  local function buildOneChangerList()
    clearKids(listScroll); local items, q, filtered = getPlotBrainrots(), string.lower(searchText or ""), {}
    for _, e in ipairs(items) do if q == "" or string.find(string.lower(e.name), q, 1, true) then table.insert(filtered, e) end end
    if #filtered == 0 then
      create("TextLabel", { Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, Text = "На базах не найдено брейнротов.", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Sub, LayoutOrder = 1, Parent = listScroll })
    else
      for i, e in ipairs(filtered) do
        local name, isSel, isApp = e.name, pending[e.name] == true, applied[e.name] == true
        local card = create("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = isSel and Color3.fromRGB(72, 36, 134) or Theme.Panel2, BackgroundTransparency = isSel and 0.12 or 0.22, LayoutOrder = i, Parent = listScroll }, { corner(9), stroke(isSel and Theme.AccentBright or Theme.StrokeSoft, isSel and 1.3 or 1, isSel and 0.2 or 0.5) })
        local cardStroke = card:FindFirstChildOfClass("UIStroke")
        local chkBg = create("Frame", { Size = UDim2.fromOffset(18, 18), Position = UDim2.new(0, 8, 0.5, -9), BackgroundColor3 = isSel and Theme.Accent or Theme.Panel3, Parent = card }, { corner(5) })
        local chkTxt = create("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = isSel and "✓" or "", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBlack, TextSize = 12, Parent = chkBg }); chkTxt:SetAttribute("NoTranslate", true)
        local rOff = 8
        if isApp then local b1 = badgeLbl(card, "1 OF 1", Theme.OneBg, Theme.OneText, 1, Theme.OneStroke); b1:SetAttribute("NoTranslate", true); b1.AnchorPoint = Vector2.new(1, 0.5); b1.Position = UDim2.new(1, -rOff, 0.5, 0); rOff += 54 end
        if e.count > 1 then local bc = badgeLbl(card, "×" .. tostring(e.count), Theme.Panel3, Theme.Sub, 2); bc:SetAttribute("NoTranslate", true); bc.AnchorPoint = Vector2.new(1, 0.5); bc.Position = UDim2.new(1, -rOff, 0.5, 0); rOff += 34 end
        local nameLbl = create("TextLabel", { Size = UDim2.new(1, -(36 + rOff), 1, 0), Position = UDim2.fromOffset(34, 0), BackgroundTransparency = 1, Text = name, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card }); nameLbl:SetAttribute("NoTranslate", true)
        local hit = create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Parent = card })
        addConn(hit.MouseEnter:Connect(function() if pending[name] ~= true then tween(card, 0.12, { BackgroundColor3 = Theme.Panel3, BackgroundTransparency = 0.14 }) end end))
        addConn(hit.MouseLeave:Connect(function() local act = pending[name] == true; tween(card, 0.12, { BackgroundColor3 = act and Color3.fromRGB(72, 36, 134) or Theme.Panel2, BackgroundTransparency = act and 0.12 or 0.22 }) end))
        addConn(hit.MouseButton1Click:Connect(function()
          if pending[name] ~= true then
            pending[name] = true; chkTxt.Text = "✓"; tween(chkBg, 0.14, { BackgroundColor3 = Theme.Accent }); tween(card, 0.14, { BackgroundColor3 = Color3.fromRGB(72, 36, 134), BackgroundTransparency = 0.12 }); if cardStroke then tween(cardStroke, 0.14, { Color = Theme.AccentBright, Transparency = 0.2 }) end
          else
            pending[name] = nil; chkTxt.Text = ""; tween(chkBg, 0.14, { BackgroundColor3 = Theme.Panel3 }); tween(card, 0.14, { BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.22 }); if cardStroke then tween(cardStroke, 0.14, { Color = Theme.StrokeSoft, Transparency = 0.5 }) end
          end; updateStats()
        end))
      end
    end; updateStats()
  end

  addConn(plotFilterBtn.MouseButton1Click:Connect(function()
    config.oneOnlyMyPlot = not config.oneOnlyMyPlot; plotFilterBtn.Text = config.oneOnlyMyPlot and "Моя база" or "Все базы"
    tween(plotFilterBtn, 0.14, { BackgroundColor3 = config.oneOnlyMyPlot and Theme.Accent or Theme.Panel3 }); buildOneChangerList(); save(true)
  end))
  addConn(refreshBtn.MouseButton1Click:Connect(function() buildOneChangerList(); toast("Список обновлён", Theme.Accent2) end))
  addConn(searchInp:GetPropertyChangedSignal("Text"):Connect(function() searchText = searchInp.Text; buildOneChangerList() end))
  addConn(selAllBtn.MouseButton1Click:Connect(function()
    local q = string.lower(searchText or ""); for _, e in ipairs(getPlotBrainrots()) do if q == "" or string.find(string.lower(e.name), q, 1, true) then pending[e.name] = true end end; buildOneChangerList()
  end))
  addConn(clrAllBtn.MouseButton1Click:Connect(function() table.clear(pending); buildOneChangerList() end))
  addConn(applyOneBtn.MouseButton1Click:Connect(function()
    pulseBtn(applyOneBtn); table.clear(applied); local cnt = 0
    for k, val in pairs(pending) do if val == true then applied[k] = true; cnt += 1 end end
    updateOneBanners(); syncVisualOneOfOne(false); buildOneChangerList()
    config.oneApplied = (config.oneSaveSelection ~= false) and table.clone(applied) or {}; save(true)
    if cnt > 0 then toast(string.format("Поставлено 1 of 1: %d", cnt), Theme.AccentBright) else toast("Все 1 of 1 сняты", Theme.Sub) end
  end))

  addConn(workspace.DescendantAdded:Connect(function(desc)
    if env.__GranpaHUBUnloaded then return end
    if desc.Name == "1OF1Banner" and desc.Parent then task.wait(0.1); local dn = desc.Parent:FindFirstChild("DisplayName"); if dn and dn:IsA("TextLabel") then applyBannerState(desc, dn.Text) end end
  end))
  local autoRefreshPending = false
  local function scheduleAutoRefresh()
    if config.oneAutoRefresh == false or autoRefreshPending or env.__GranpaHUBUnloaded then return end; autoRefreshPending = true
    task.delay(0.7, function() autoRefreshPending = false; if not env.__GranpaHUBUnloaded and screenGui.Parent and config.oneAutoRefresh ~= false then buildOneChangerList() end end)
  end
  local plotsFolder = workspace:FindFirstChild("Plots")
  if plotsFolder then addConn(plotsFolder.DescendantAdded:Connect(scheduleAutoRefresh)); addConn(plotsFolder.DescendantRemoving:Connect(scheduleAutoRefresh)) end

  function OneChanger.SyncVisual() syncVisualOneOfOne(false) end
  function OneChanger.Refresh() buildOneChangerList() end
  function OneChanger.Unload() env.__GranpaHUBUnloaded = true; syncVisualOneOfOne(true); table.clear(applied); updateOneBanners() end
  tabDefs[7].onShow = buildOneChangerList
  task.spawn(function() task.wait(0.5); buildOneChangerList(); updateOneBanners(); syncVisualOneOfOne(false) end)
end

-- Вкладка 8: Настройки (единственная смена языка RU/EN и общий конфиг)
local buildSettingsTab
function buildSettingsTab()
  clearKids(cfgScroll)
  local function cfgCard(order, title, desc)
    local card = create("Frame", { Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 0.2, LayoutOrder = order, Parent = cfgScroll }, { corner(11), stroke(Theme.StrokeSoft, 1, 0.48) })
    create("TextLabel", { Size = UDim2.new(1, -150, 0, 17), Position = UDim2.fromOffset(12, 8), BackgroundTransparency = 1, Text = title, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
    create("TextLabel", { Size = UDim2.new(1, -150, 0, 26), Position = UDim2.fromOffset(12, 25), BackgroundTransparency = 1, Text = desc, TextWrapped = true, Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = card })
    return card
  end
  local function cfgToggle(card, getter, setter)
    local b = create("TextButton", { Size = UDim2.fromOffset(52, 26), Position = UDim2.new(1, -64, 0.5, -13), BackgroundColor3 = Theme.Panel3, AutoButtonColor = false, Text = "", Parent = card }, { corner(13), stroke(Theme.StrokeSoft, 1, 0.35) })
    local dot = create("Frame", { Size = UDim2.fromOffset(20, 20), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Theme.Sub, Parent = b }, { corner(10) })
    local function paint() local on = getter(); tween(b, 0.16, { BackgroundColor3 = on and Theme.Green or Theme.Panel3 }); tween(dot, 0.16, { Position = UDim2.fromOffset(on and 29 or 3, 3), BackgroundColor3 = on and Color3.new(1,1,1) or Theme.Sub }) end
    addConn(b.MouseButton1Click:Connect(function() setter(not getter()); paint() end)); paint(); return b
  end

  local cKey = cfgCard(1, "Клавиша скрытия меню", "Скрывает и открывает окно. Бинды: Q — спавн, R — запрос трейда, G — принять/Ready/Accept.")
  local keyBtn = makeActionBtn(cKey, config.key, 96, Theme.Panel3, Theme.Text, Theme.Accent); keyBtn.Position = UDim2.new(1, -108, 0.5, -14)
  addConn(keyBtn.MouseButton1Click:Connect(function() State.rebindingTarget = "UI"; keyBtn.Text = "нажмите..." end))

  local cAuto = cfgCard(2, "Автосохранение", "Сохраняет брейнротов, позиции, деньги, Index и настройки в BrainrotSpawner/config.json.")
  cfgToggle(cAuto, function() return config.autoSave end, function(v) config.autoSave = v; save(true) end)
  local cOff = cfgCard(3, "Оффлайн-деньги", "При входе каждый брейнрот получает доход за время отсутствия (до лимита игры).")
  cfgToggle(cOff, function() return config.offline end, function(v) config.offline = v; save(true) end)
  local cSave = cfgCard(4, "Сохранить сейчас", "Записывает текущее состояние в файл.")
  local saveBtn = makeActionBtn(cSave, "Сохранить", 96, Theme.Accent, Theme.Text, Theme.AccentBright); saveBtn.Position = UDim2.new(1, -108, 0.5, -14)
  addConn(saveBtn.MouseButton1Click:Connect(function() toast(save(true) and ("сохранено в " .. SAVE_FILE) or "экзекутор без writefile", Theme.Green) end))
  local cResetM = cfgCard(5, "Сбросить визуальные деньги", "Убирает из HUD все деньги от визуальных брейнротов.")
  local resetMBtn = makeActionBtn(cResetM, "Сбросить", 96, Theme.DangerBg, Theme.Danger, Theme.Danger); resetMBtn.Position = UDim2.new(1, -108, 0.5, -14)
  addConn(resetMBtn.MouseButton1Click:Connect(function() bus.cmd:Fire("resetMoney") end))
  local cDel = cfgCard(6, "Удалить сохранение", "Удаляет config.json (текущие брейнроты останутся до выхода из игры).")
  local delBtn = makeActionBtn(cDel, "Удалить", 96, Theme.DangerBg, Theme.Danger, Theme.Danger); delBtn.Position = UDim2.new(1, -108, 0.5, -14)
  addConn(delBtn.MouseButton1Click:Connect(function() pcall(function() if delfile and isfile and isfile(SAVE_FILE) then delfile(SAVE_FILE) end end); config.autoSave = false; toast("сохранение удалено (автосейв выключен)", Theme.Danger); buildSettingsTab() end))
  local cOpen = cfgCard(7, "Открывать меню при запуске", "Вкл: меню открыто сразу при запуске. Выкл: скрыто (открывается клавишей).")
  cfgToggle(cOpen, function() return config.openOnStart ~= false end, function(v) config.openOnStart = v; save(true) end)
  local cSize = cfgCard(8, "Размер окна", "Перетащите правый нижний угол или сбросьте размер по умолчанию.")
  local sizeBtn = makeActionBtn(cSize, "Сброс размера", 110, Theme.Panel3, Theme.Text, Theme.Accent); sizeBtn.Position = UDim2.new(1, -122, 0.5, -14)
  addConn(sizeBtn.MouseButton1Click:Connect(function() config.winW, config.winH = DEFAULT_W, DEFAULT_H; tween(win, 0.25, { Size = UDim2.fromOffset(DEFAULT_W, DEFAULT_H) }, Enum.EasingStyle.Back); save(true) end))
  local cLang = cfgCard(9, "Язык интерфейса", "Меняет язык меню (RU / EN). Трейд и интерфейс игры переводит Roblox.")
  for idx, pair in { { "ru", "RU" }, { "en", "EN" } } do
    local act = Lang.lang == pair[1]; local lb = makeActionBtn(cLang, pair[2], 46, act and Theme.Accent or Theme.Panel3, Theme.Text, act and Theme.AccentBright or Theme.StrokeSoft)
    lb.Position = UDim2.new(1, -12 - (3 - idx) * 52, 0.5, -14)
    addConn(lb.MouseButton1Click:Connect(function() if Lang.lang == pair[1] then return end; config.lang = pair[1]; Lang.set(pair[1]); save(true); buildSettingsTab() end))
  end
  State.statusFileLbl = create("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, LayoutOrder = 99, Text = "", Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = cfgScroll })
end

local function triggerSpawn()
  if not State.sel.index or not bus.ready then if not State.sel.index then toast("сначала выберите брейнрота", Theme.Danger) end; return end
  pulseBtn(spawnBtn); bus.cmd:Fire("spawn", { index = State.sel.index, mutation = State.sel.mutation, traits = table.clone(State.sel.traits) })
end
addConn(spawnBtn.MouseEnter:Connect(function() if State.sel.index then tween(spawnBtn, 0.14, { BackgroundColor3 = Color3.fromRGB(192, 132, 252) }) end end))
addConn(spawnBtn.MouseLeave:Connect(function() tween(spawnBtn, 0.14, { BackgroundColor3 = Theme.Accent }) end))
addConn(spawnBtn.MouseButton1Click:Connect(triggerSpawn))

local function getFitScale() local cam = workspace.CurrentCamera; if not cam then return 1 end; local vp = cam.ViewportSize; return math.clamp(math.min(vp.X / (win.Size.X.Offset + 32), vp.Y / (win.Size.Y.Offset + 32)), 0.45, 1) end
local function setHubVisible(visible, instant)
  State.hubVisible = visible; bus.cmd:Fire("hubVisible", visible); local fit = getFitScale()
  if instant then win.Visible, uiScale.Scale, floatOrb.Visible = visible, fit, not visible and not State.settingsInGame; return end
  if visible then
    floatOrb.Visible, State.animLock, win.Visible, uiScale.Scale = false, true, true, fit * 0.86
    local tw = tween(uiScale, 0.28, { Scale = fit }, Enum.EasingStyle.Back, Enum.EasingDirection.Out); tw.Completed:Once(function() State.animLock = false end)
  else
    State.animLock = true; local tw = tween(uiScale, 0.18, { Scale = fit * 0.88 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
    tw.Completed:Once(function() State.animLock = false; if not State.hubVisible then win.Visible, floatOrb.Visible = false, not State.settingsInGame end end)
  end
end
addConn(minBtn.MouseButton1Click:Connect(function() setHubVisible(false) end))
addConn(floatOrb.MouseButton1Click:Connect(function() setHubVisible(true) end))

pcall(function() local pps = clonerefFn(game:GetService("ProximityPromptService")); addConn(pps.PromptShown:Connect(function() State.promptsShown += 1 end)); addConn(pps.PromptHidden:Connect(function() State.promptsShown = math.max(0, State.promptsShown - 1) end)) end)

addConn(UserInputService.InputBegan:Connect(function(inp, gp)
  if inp.UserInputType ~= Enum.UserInputType.Keyboard then return end
  if State.rebindingTarget then
    local target = State.rebindingTarget; State.rebindingTarget = nil
    if inp.KeyCode ~= Enum.KeyCode.Escape and inp.KeyCode ~= Enum.KeyCode.Unknown then
      if target == "UI" then config.key = inp.KeyCode.Name; footerVerLbl.Text = "GranpaHUB v" .. version .. " • " .. config.key
      elseif target == "OG" then config.ogMasterKey = inp.KeyCode.Name end
    end
    if target == "UI" then buildSettingsTab() else OG.RefreshKeyBtn() end; save(true); return
  end
  if inp.KeyCode.Name == config.key then
    if not UserInputService:GetFocusedTextBox() and (config.key ~= "F" or State.promptsShown == 0) then setHubVisible(not State.hubVisible) end; return
  end
  if gp or UserInputService:GetFocusedTextBox() then return end
  if inp.KeyCode.Name == config.ogMasterKey then
    OG.SetMaster(not config.ogEnabled)
  elseif inp.KeyCode == Enum.KeyCode.Q then
    triggerSpawn()
  elseif inp.KeyCode == Enum.KeyCode.R then
    if bus.ready then bus.cmd:Fire("simReceiveInvite") end
  elseif inp.KeyCode == Enum.KeyCode.G then
    if bus.ready then
      local sim = bus.sim
      if sim and sim.state == "invite_in" then
        bus.cmd:Fire("simAcceptInvite")
      elseif sim and sim.state == "open" then
        if not sim.allReady and not sim.botReady then
          bus.cmd:Fire("simBot", "ready")
        elseif sim.allReady and not sim.botAcc then
          bus.cmd:Fire("simBot", "accept")
        end
      end
    end
  end
end))

bus.histTemplates = function(btn)
  if not (getconnections and (debug.getupvalues or getupvalues)) then return nil end; local getUp = debug.getupvalues or getupvalues; local out, seen = {}, {}
  local function scan(fnRef, depth)
    if depth > 4 or seen[fnRef] then return end; seen[fnRef] = true; local ok, ups = pcall(getUp, fnRef); if not ok or type(ups) ~= "table" then return end
    for _, val in ups do
      if typeof(val) == "Instance" and val.Parent == nil and (val.Name == "ClosedTemplate" or val.Name == "OpenedTemplate") then out[val.Name] = out[val.Name] or val
      elseif type(val) == "function" and (not iscclosure or not iscclosure(val)) then scan(val, depth + 1) end
    end
  end
  for _, c in getconnections(btn.Activated) do if type(c.Function) == "function" then scan(c.Function, 0) end end; return out.ClosedTemplate, out.OpenedTemplate
end

local function onEngineReady()
  State.catalog = bus.catalog; for _, a in State.catalog.animals do State.animalsById[a.name] = a end
  buildCatalogUI(); filterAnimals(); buildBaseTab(); syncSimConfig(); buildTradeTab(); buildSettingsTab(); refreshPreviewInfo()
  tabDefs[1].sub = ("%d брейнротов • %d мутаций • %d трейтов"):format(#State.catalog.animals, #State.catalog.mutations, #State.catalog.traits)
  selectTab(State.curTab)
  if loadedSave then bus.cmd:Fire("restore", loadedSave) end
  OneChanger.SyncVisual(); OneChanger.Refresh()
end

addConn(bus.evt.Event:Connect(function(ev, a1, a2, a3)
  if ev == "ready" then local ok, err = pcall(onEngineReady); if not ok then warn("[GranpaHUB] GUI error: " .. tostring(err)); table.insert(bus.logs, "GUI ERROR: " .. tostring(err)) end
  elseif ev == "preview" then if a1 == State.previewToken then pcall(onPreviewReady) end
  elseif ev == "fakes" then pcall(buildBaseTab); pcall(OneChanger.SyncVisual); pcall(OneChanger.Refresh)
  elseif ev == "sim" or ev == "simPlayers" then local tb = UserInputService:GetFocusedTextBox(); if tb and tb:IsDescendantOf(tabFrames[5]) then State.tradeFocused = true else pcall(buildTradeTab) end
  elseif ev == "autoFillPartner" then
    if type(a1) == "string" and a1 ~= "" then config.simBotName = a1; save(true); toast("Авто-ник: @" .. a1, Theme.Accent2); local tb = UserInputService:GetFocusedTextBox(); if not (tb and tb:IsDescendantOf(tabFrames[5])) then pcall(buildTradeTab) end end
  elseif ev == "autoFillLastBrainrot" then pcall(applyAutoFillBrainrot, a1)
  elseif ev == "hubToggle" then State.settingsInGame = true; setHubVisible(not State.hubVisible)
  elseif ev == "restored" then toast(("Восстановлено %d брейнротов • оффлайн %s"):format(a1, a2 >= 60 and (math.floor(a2 / 60) .. "min") or (a2 .. "s")), Theme.Green); pcall(OneChanger.SyncVisual)
  elseif ev == "spawned" and a3 then save(); pcall(OneChanger.SyncVisual)
  elseif ev == "simfail" then toast(tostring(a1), Theme.Danger)
  elseif ev == "spawned" then local disp = State.sel.index and (State.animalsById[State.sel.index] and State.animalsById[State.sel.index].display) or "Brainrot"; toast(disp .. " добавлен в слот #" .. tostring(a2), Theme.Green); save(); pcall(OneChanger.SyncVisual)
  elseif ev == "spawnfail" then toast("Не удалось заспавнить: " .. tostring(a1), Theme.Danger) end
end))

local lastLogT, lastLogLen, lastSaveT, lastUiT = 0, 0, 0, 0
addConn(RunService.Heartbeat:Connect(function()
  local now = os.clock()
  if State.toastUntil > 0 and now > State.toastUntil then State.toastUntil = 0; tween(toastLbl, 0.28, { Position = UDim2.new(0.5, SIDE_W / 2, 1, 16) }) end
  if now - lastUiT > 0.5 then
    lastUiT = now; moneyValLbl.Text = ((bus.money or 0) >= 0 and "+$" or "-$") .. fmtShort(math.abs(bus.money or 0), 2)
    if State.hubVisible and not State.animLock then uiScale.Scale = getFitScale() end
    if State.statusFileLbl then State.statusFileLbl.Text = "файл: workspace/" .. SAVE_FILE .. (lastSaveTime and ("  •  сохранено " .. lastSaveTime) or "") end
    if not State.settingsInGame then local pg = localPlayer:FindFirstChildOfClass("PlayerGui"); local sg = pg and pg:FindFirstChild("Settings"); if sg and sg:FindFirstChild("GranpaHUB", true) then State.settingsInGame = true; floatOrb.Visible = false end end
  end
  if now - lastSaveT > 5 and bus.state then lastSaveT = now; save() end
  if writefile and (now - lastLogT > 2 and #bus.logs ~= lastLogLen) then lastLogT = now; lastLogLen = #bus.logs; pcall(function() if makefolder and isfolder and not isfolder(SAVE_DIR) then makefolder(SAVE_DIR) end; writefile(SAVE_DIR .. "/log.txt", table.concat(bus.logs, "\n")) end) end
end))

local destroyed = false
local function destroyHub()
  if destroyed then return end; destroyed = true; save()
  pcall(OG.Unload); pcall(OneChanger.Unload); pcall(function() bus.cmd:Fire("shutdown") end)
  for _, c in conns do pcall(function() c:Disconnect() end) end
  clearPreviewModel(); pcall(function() screenGui:Destroy() end); env.__BRSpawner = nil
end
addConn(closeBtn.MouseButton1Click:Connect(destroyHub))
env.__BRSpawner = { Destroy = destroyHub, bus = bus, version = version, save = save }

selectTab(1); refreshPreviewInfo()
if config.openOnStart == false then setHubVisible(false, true); bus.hubVisible = false else setHubVisible(true, false) end
task.spawn(motorRunner, motorFn, sandboxEnv, bus)