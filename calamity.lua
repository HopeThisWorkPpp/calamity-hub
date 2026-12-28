-- core: lifecycle, config, packets, entities
local env = (type(getgenv) == "function") and getgenv() or _G
if env.TitanHub then env.TitanHub.unload() end
if env.Calamity then env.Calamity.unload() end

local C = { running = true, cleanup = {}, values = {} }
local function svc(n) return game:GetService(n) end
local Players, RS, Http, Tags = svc("Players"), svc("ReplicatedStorage"), svc("HttpService"), svc("CollectionService")
C.me = Players.LocalPlayer
C.GAME_PLACE, C.MENU_PLACE = 92364864530407, 113191753203169 -- paired in Titan sources
local PACKET_INPUT = 0x03 -- captured on PlaceVersion 1341
local CFG = "calamity_config.json"

function C.give(x) C.cleanup[#C.cleanup + 1] = x return x end
function C.connect(sig, fn) return C.give(sig:Connect(fn)) end
function C.loop(interval, step)
    C.give(task.spawn(function()
        while C.running do
            local ok, err = pcall(step)
            if not ok then warn("[calamity] " .. tostring(err)) end
            task.wait(interval)
        end
    end))
end

if type(isfile) == "function" and isfile(CFG) then
    local ok, data = pcall(function() return Http:JSONDecode(readfile(CFG)) end)
    if ok and type(data) == "table" then C.values = data end
end
local pending = false
function C.set(id, v)
    C.values[id] = v
    if pending or type(writefile) ~= "function" then return end
    pending = true
    task.delay(1, function()
        pending = false
        pcall(writefile, CFG, Http:JSONEncode(C.values))
    end)
end

function C.parts()
    local c = C.me.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    local r = c and c:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health > 0 then return c, h, r end
end
function C.attr(name)
    local v = C.me:GetAttribute(name)
    if v == nil and C.me.Character then v = C.me.Character:GetAttribute(name) end
    return v
end

local function inputBytes(name, down, value)
    local head = string.char(PACKET_INPUT, #name) .. name .. string.char(down and 1 or 0)
    if value == nil then return head .. "\28\0" end
    if type(value) == "string" then return head .. "\11" .. string.char(#value) .. value end
    return head .. "\22" .. string.pack("<fff", value.X, value.Y, value.Z)
end
function C.send(name, down, value)
    local n = RS:FindFirstChild("Networking")
    n = n and n:FindFirstChild("Networker")
    n = n and n:FindFirstChild("RemoteEvent")
    if n then pcall(function() n:FireServer(buffer.fromstring(inputBytes(name, down, value))) end) end
end

function C.hostile(m)
    for _, a in ipairs({ "Curse", "CurseGrade", "CurseUserGrade", "Boss", "BossId" }) do
        local v = m:GetAttribute(a)
        if v ~= nil and v ~= false then return true end
    end
    return false
end
function C.entities()
    local out = {}
    for _, m in ipairs(Tags:GetTagged("Entity")) do
        if m:IsA("Model") and m ~= C.me.Character and m:IsDescendantOf(workspace) then
            local r, h = m:FindFirstChild("HumanoidRootPart"), m:FindFirstChildOfClass("Humanoid")
            if r and h and h.Health > 0 then
                out[#out + 1] = { model = m, root = r, player = Players:GetPlayerFromCharacter(m) }
            end
        end
    end
    return out
end

function C.unload()
    if not C.running then return end
    C.running = false
    for i = #C.cleanup, 1, -1 do
        local x = C.cleanup[i]
        local k = typeof(x)
        if k == "RBXScriptConnection" then x:Disconnect()
        elseif k == "Instance" then x:Destroy()
        elseif k == "thread" then pcall(task.cancel, x)
        else pcall(x) end
    end
    env.Calamity = nil
end
env.Calamity = C

-- ui: window, sidebar, two-column cards
-- ui: compact window, collapsible sidebar, two columns of cards, floating map
local UIS = game:GetService("UserInputService")
local rgb = Color3.fromRGB
local BG, SIDE, CARD, FIELD = rgb(15, 15, 16), rgb(17, 17, 18), rgb(22, 22, 24), rgb(31, 31, 34)
local TEXT, DIM, ACCENT = rgb(240, 240, 242), rgb(132, 132, 140), rgb(235, 235, 240)
local HOT = rgb(214, 58, 82)
local W, H, SIDE_W = 600, 420, 140
local UI = { pages = {}, toggles = {} }
local Tween = game:GetService("TweenService")
local function tween(o, p) Tween:Create(o, TweenInfo.new(0.14, Enum.EasingStyle.Quad), p):Play() end

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function round(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o) return o end
local function text(parent, str, props)
    local p = { BackgroundTransparency = 1, Text = str, TextColor3 = TEXT, Font = Enum.Font.GothamMedium,
        TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 18) }
    for k, v in pairs(props or {}) do p[k] = v end
    return new("TextLabel", p, parent)
end
local function btn(parent, str, props)
    local p = { Text = str, TextColor3 = TEXT, Font = Enum.Font.GothamMedium, TextSize = 12,
        BackgroundColor3 = FIELD, AutoButtonColor = true, Size = UDim2.new(1, 0, 0, 26), BorderSizePixel = 0 }
    for k, v in pairs(props or {}) do p[k] = v end
    return round(new("TextButton", p, parent), 6)
end
-- game element: skill icons from the game's own SkillBook
local book = {}
pcall(function() book = require(game:GetService("ReplicatedStorage").Titan.SkillBook).Pages or {} end)
local icons = {}
for _, page in pairs(book) do if type(page) == "table" and type(page.Icon) == "string" and page.Icon ~= "" then icons[#icons + 1] = page.Icon end end
table.sort(icons)
local function stack(o, gap) new("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder }, o) end
local function isPress(i) return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 end

local gui = C.give(new("ScreenGui", { Name = "Calamity", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true },
    (type(gethui) == "function" and gethui()) or C.me:WaitForChild("PlayerGui")))

local function draggable(handle, target)
    local drag, from, base
    handle.InputBegan:Connect(function(i)
        if isPress(i) then drag, from, base = i, i.Position, target.Position end
    end)
    C.connect(UIS.InputChanged, function(i)
        if drag and (i == drag or i.UserInputType == Enum.UserInputType.MouseMovement) then
            local d = i.Position - from
            target.Position = UDim2.new(base.X.Scale, base.X.Offset + d.X, base.Y.Scale, base.Y.Offset + d.Y)
        end
    end)
    C.connect(UIS.InputEnded, function(i) if i == drag then drag = nil end end)
end

local win = round(new("Frame", { Size = UDim2.fromOffset(W, H), Position = UDim2.fromScale(0.5, 0.5),
    AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = BG, BorderSizePixel = 0 }, gui), 10)
local scale = new("UIScale", {}, win)
local function fit()
    local vp = workspace.CurrentCamera.ViewportSize
    scale.Scale = math.min(1, (vp.X - 40) / W, (vp.Y - 24) / H)
end
fit()
C.connect(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), fit)
local openBtn = btn(gui, "C", { Size = UDim2.fromOffset(38, 38), Position = UDim2.new(0, 10, 0.3, 0), TextSize = 17, TextColor3 = HOT })
openBtn.Activated:Connect(function() win.Visible = not win.Visible end)

local side = round(new("Frame", { Size = UDim2.new(0, SIDE_W, 1, 0), BackgroundColor3 = SIDE, BorderSizePixel = 0 }, win), 10)
text(side, "CALAMITY", { Position = UDim2.fromOffset(14, 8), Font = Enum.Font.GothamBold, TextSize = 14 })
text(side, "v2.0", { Position = UDim2.fromOffset(14, 24), TextSize = 10, TextColor3 = DIM })
local nav = new("ScrollingFrame", { Position = UDim2.fromOffset(4, 48), Size = UDim2.new(1, -8, 1, -96), BorderSizePixel = 0,
    BackgroundTransparency = 1, ScrollBarThickness = 2, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, side)
stack(nav, 2)
local face = round(new("ImageLabel", { Position = UDim2.new(0, 10, 1, -40), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = FIELD }, side), 15)
task.spawn(function()
    local ok, img = pcall(function()
        return game:GetService("Players"):GetUserThumbnailAsync(C.me.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
    end)
    if ok and C.running then face.Image = img end
end)
text(side, C.me.DisplayName, { Position = UDim2.new(0, 46, 1, -34), Size = UDim2.new(1, -50, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd })

local main = new("Frame", { Position = UDim2.fromOffset(SIDE_W, 0), Size = UDim2.new(1, -SIDE_W, 1, 0), BackgroundTransparency = 1 }, win)
local top = new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, Active = true }, main)
local burger = btn(top, "=", { Size = UDim2.fromOffset(22, 22), Position = UDim2.fromOffset(6, 8), BackgroundTransparency = 1 })
burger.Activated:Connect(function()
    side.Visible = not side.Visible
    local x = side.Visible and SIDE_W or 0
    main.Position, main.Size = UDim2.fromOffset(x, 0), UDim2.new(1, -x, 1, 0)
end)
local crumb = text(top, "", { Position = UDim2.fromOffset(32, 10), Size = UDim2.fromOffset(150, 18), Font = Enum.Font.GothamBold })
local pill = round(new("Frame", { Position = UDim2.new(0.5, -52, 0, 7), Size = UDim2.fromOffset(130, 24), BackgroundColor3 = CARD, BorderSizePixel = 0 }, top), 12)
UI.water = text(pill, "", { Size = UDim2.fromScale(1, 1), TextSize = 11, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Center })
UI.pill = pill
local search = round(new("TextBox", { Position = UDim2.new(1, -112, 0, 7), Size = UDim2.fromOffset(104, 24), BackgroundColor3 = CARD,
    Text = "", PlaceholderText = "search...", TextColor3 = TEXT, PlaceholderColor3 = DIM, Font = Enum.Font.Gotham, TextSize = 11, ClearTextOnFocus = false }, top), 6)
draggable(top, win)

local current
local function filter()
    local q = string.lower(search.Text)
    for _, card in ipairs(current and current.cards or {}) do
        card.frame.Visible = q == "" or string.find(card.words, q, 1, true) ~= nil
    end
end
search:GetPropertyChangedSignal("Text"):Connect(filter)

-- top-down radar: you are white, players blue, hostiles red
local function radar(f, halfX, halfY)
    local dots = {}
    C.loop(0.25, function()
        local _, _, root = C.parts()
        for _, d in ipairs(dots) do d.Visible = false end
        if not root or not f.Visible then return end
        local n = 0
        local function dot(x, y, color)
            n = n + 1
            dots[n] = dots[n] or round(new("Frame", { Size = UDim2.fromOffset(6, 6), AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0 }, f), 3)
            dots[n].Position, dots[n].BackgroundColor3, dots[n].Visible = UDim2.new(0.5, x, 0.5, y), color, true
        end
        dot(0, 0, TEXT)
        for _, e in ipairs(C.entities()) do
            local d = (e.root.Position - root.Position) * 0.25 -- 4 studs per pixel
            if (e.player or C.hostile(e.model)) and math.abs(d.X) < halfX and math.abs(d.Z) < halfY then
                dot(d.X, d.Z, e.player and rgb(90, 180, 255) or HOT)
            end
        end
    end)
end

local mapPill = btn(gui, "Map  v", { Size = UDim2.fromOffset(96, 30), Position = UDim2.new(1, -112, 0.42, 0), BackgroundColor3 = CARD })
local mapBox = round(new("Frame", { Size = UDim2.fromOffset(170, 170), Position = UDim2.fromOffset(-74, 34), BackgroundColor3 = BG,
    ClipsDescendants = true, Visible = false }, mapPill), 8)
mapPill.Activated:Connect(function() mapBox.Visible = not mapBox.Visible end)
draggable(mapPill, mapPill)
radar(mapBox, 80, 80)
UI.mapPill = mapPill

local groups, groupCount, pageCount = {}, 0, 0
local function group(name)
    if groups[name] then return groups[name] end
    groupCount = groupCount + 1
    local holder = new("Frame", { Size = UDim2.new(1, -2, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = groupCount }, nav)
    stack(holder, 2)
    local head = btn(holder, "  " .. name .. "   v", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, TextColor3 = DIM,
        TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 0 })
    local list = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1 }, holder)
    stack(list, 2)
    head.Activated:Connect(function()
        list.Visible = not list.Visible
        head.Text = "  " .. name .. (list.Visible and "   v" or "   >")
    end)
    groups[name] = list
    return list
end

function UI.page(groupName, name)
    pageCount = pageCount + 1
    local page = { cards = {} }
    local holder = new("Frame", { Position = UDim2.fromOffset(4, 40), Size = UDim2.new(1, -8, 1, -44), BackgroundTransparency = 1, Visible = false }, main)
    local cols = {}
    for i = 1, 2 do
        cols[i] = new("ScrollingFrame", { Position = UDim2.new((i - 1) * 0.5, (i - 1) * 3, 0, 0), Size = UDim2.new(0.5, -3, 1, 0),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, holder)
        stack(cols[i], 6)
    end
    local tab = btn(group(groupName), "", { BackgroundColor3 = SIDE, LayoutOrder = pageCount, Size = UDim2.new(1, 0, 0, 28) })
    if #icons > 0 then
        new("ImageLabel", { Image = icons[pageCount % #icons + 1], Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(10, 6), BackgroundTransparency = 1 }, tab)
    end
    text(tab, name, { Position = UDim2.fromOffset(32, 5) })
    local mark = round(new("Frame", { Size = UDim2.fromOffset(3, 16), Position = UDim2.new(0, 0, 0.5, -8), BackgroundColor3 = ACCENT, BorderSizePixel = 0, Visible = false }, tab), 2)
    function page.show()
        if current then
            current.holder.Visible, current.mark.Visible = false, false
            current.tab.BackgroundColor3 = SIDE
        end
        current, holder.Visible, mark.Visible = page, true, true
        tab.BackgroundColor3 = CARD
        holder.Position = UDim2.fromOffset(4, 48)
        tween(holder, { Position = UDim2.fromOffset(4, 40) })
        crumb.Text = groupName .. "  >  " .. name
        filter()
    end
    page.holder, page.tab, page.mark = holder, tab, mark
    tab.Activated:Connect(page.show)

    function page.card(column, title)
        local frame = round(new("Frame", { Size = UDim2.new(1, -3, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = CARD, BorderSizePixel = 0, LayoutOrder = #page.cards }, cols[column]), 8)
        new("UIPadding", { PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 9), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, frame)
        stack(frame, 6)
        local head = btn(frame, "", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24) })
        local box = round(new("Frame", { Size = UDim2.fromOffset(22, 22), BackgroundColor3 = FIELD, BorderSizePixel = 0 }, head), 6)
        if #icons > 0 then
            new("ImageLabel", { Image = icons[(#page.cards * 3 + column + pageCount) % #icons + 1], Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(3, 3), BackgroundTransparency = 1 }, box)
        end
        text(head, title, { Position = UDim2.fromOffset(30, 3), Font = Enum.Font.GothamBold })
        local chevron = text(head, "v", { Position = UDim2.new(1, -12, 0, 3), Size = UDim2.fromOffset(12, 18), TextColor3 = DIM })
        local body = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1 }, frame)
        stack(body, 6)
        head.Activated:Connect(function() body.Visible = not body.Visible chevron.Text = body.Visible and "v" or ">" end)
        local info = { frame = frame, words = string.lower(title) }
        page.cards[#page.cards + 1] = info
        local card, order = {}, 0
        local function row(o, words)
            order = order + 1
            o.LayoutOrder = order
            if words then info.words = info.words .. " " .. string.lower(words) end
            return o
        end
        local function holderRow(height)
            return new("Frame", { Size = UDim2.new(1, 0, 0, height or 0), BackgroundTransparency = 1,
                AutomaticSize = height and Enum.AutomaticSize.None or Enum.AutomaticSize.Y }, body)
        end
        function card.label(str) return row(text(body, str, { TextColor3 = DIM, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y })) end
        function card.button(str, fn)
            local b = row(btn(body, str), str)
            b.Activated:Connect(function() task.spawn(function()
                local ok, err = pcall(fn)
                if not ok then warn("[calamity] " .. str .. ": " .. tostring(err)) end
            end) end)
            return b
        end
        -- two buttons per line: { {name, fn}, ... }
        function card.buttons(list)
            local grid = row(holderRow())
            new("UIGridLayout", { CellSize = UDim2.new(0.5, -3, 0, 26), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
            for i, item in ipairs(list) do
                info.words = info.words .. " " .. string.lower(item[1])
                btn(grid, item[1], { LayoutOrder = i }).Activated:Connect(function() pcall(item[2]) end)
            end
        end
        function card.toggle(id, str, fn)
            local b = row(btn(body, "", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20) }), str)
            local check = round(new("TextLabel", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(0, 2), BorderSizePixel = 0,
                TextColor3 = BG, Font = Enum.Font.GothamBold, TextSize = 12 }, b), 4)
            text(b, str, { Position = UDim2.fromOffset(24, 1), Size = UDim2.new(1, -24, 0, 18) })
            local state = C.values[id] == true
            local function paint()
                tween(check, { BackgroundColor3 = state and ACCENT or FIELD })
                check.Text = state and "✓" or ""
            end
            local function set(v)
                if state == v then return end
                state = v
                C.set(id, v)
                paint()
                if fn then fn(v) end
            end
            UI.toggles[id] = set
            b.Activated:Connect(function() set(not state) end)
            paint()
            if state and fn then task.defer(fn, true) end
        end
        -- options is a list, or a function that returns one each time the list opens
        function card.dropdown(id, str, options, default, fn)
            row(text(body, str), str)
            local value = type(C.values[id]) == "string" and C.values[id] or default
            local b = row(btn(body, value .. "   v"))
            local list = row(holderRow())
            list.Visible = false
            stack(list, 2)
            b.Activated:Connect(function()
                list.Visible = not list.Visible
                if not list.Visible then return end
                for _, old in ipairs(list:GetChildren()) do if old:IsA("TextButton") then old:Destroy() end end
                for i, option in ipairs(type(options) == "function" and options() or options) do
                    btn(list, option, { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = BG }).Activated:Connect(function()
                        value, b.Text, list.Visible = option, option .. "   v", false
                        C.set(id, option)
                        if fn then fn(option) end
                    end)
                end
            end)
            return function() return value end
        end
        function card.input(id, placeholder, secret)
            local box2 = row(round(new("TextBox", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = FIELD, BorderSizePixel = 0, ClearTextOnFocus = secret == true,
                Text = secret and "" or (C.values[id] or ""), PlaceholderText = (secret and C.values[id]) and "saved (tap to replace)" or placeholder,
                TextColor3 = TEXT, PlaceholderColor3 = DIM, Font = Enum.Font.Gotham, TextSize = 11 }, body), 6), placeholder)
            box2.FocusLost:Connect(function()
                if box2.Text == "" then return end
                C.set(id, box2.Text)
                if secret then box2.Text, box2.PlaceholderText = "", "saved (tap to replace)" end
            end)
        end
        -- returns a function that takes a list of rows, each a list with one value per header
        function card.table(headers)
            local t = row(holderRow(), table.concat(headers, " "))
            stack(t, 2)
            local lines = {}
            local function line(i)
                if lines[i] then return lines[i] end
                local f = new("Frame", { Size = UDim2.new(1, 0, 0, 18), BackgroundColor3 = FIELD, BorderSizePixel = 0,
                    BackgroundTransparency = i % 2 == 0 and 0.5 or 1, LayoutOrder = i }, t)
                local cells = {}
                for c = 1, #headers do
                    cells[c] = text(f, "", { Position = UDim2.new((c - 1) / #headers, 4, 0, 0), Size = UDim2.new(1 / #headers, -4, 1, 0),
                        TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = i == 0 and DIM or TEXT })
                end
                lines[i] = { frame = f, cells = cells }
                return lines[i]
            end
            for c, h2 in ipairs(headers) do line(0).cells[c].Text = h2 end
            return function(rows)
                for i, values in ipairs(rows) do
                    local l = line(i)
                    l.frame.Visible = true
                    for c = 1, #headers do l.cells[c].Text = tostring(values[c] or "-") end
                end
                for i = #rows + 1, #lines do lines[i].frame.Visible = false end
            end
        end
        function card.tiles(names)
            local grid = row(holderRow(), table.concat(names, " "))
            new("UIGridLayout", { CellSize = UDim2.new(0.5, -3, 0, 38), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
            local values = {}
            for i, name in ipairs(names) do
                local t = round(new("Frame", { BackgroundColor3 = FIELD, BorderSizePixel = 0, LayoutOrder = i }, grid), 6)
                values[name] = text(t, "-", { Position = UDim2.fromOffset(7, 3), Size = UDim2.new(1, -10, 0, 18), Font = Enum.Font.GothamBold, TextTruncate = Enum.TextTruncate.AtEnd })
                text(t, name, { Position = UDim2.fromOffset(7, 20), Size = UDim2.new(1, -10, 0, 14), TextSize = 9, TextColor3 = DIM })
            end
            return function(name, v) values[name].Text = tostring(v) end
        end
        function card.slider(id, str, min, max, default)
            local v = math.clamp(tonumber(C.values[id]) or default, min, max)
            C.values[id] = v
            local cap = row(text(body, str), str)
            local val = text(cap, tostring(v), { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = DIM })
            local bar = row(new("TextButton", { Text = "", Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1 }, body))
            local rail = round(new("Frame", { Size = UDim2.new(1, 0, 0, 4), Position = UDim2.new(0, 0, 0.5, -2), BackgroundColor3 = FIELD, BorderSizePixel = 0 }, bar), 2)
            local fill = round(new("Frame", { BackgroundColor3 = ACCENT, BorderSizePixel = 0 }, rail), 2)
            local knob = round(new("Frame", { Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = TEXT, BorderSizePixel = 0 }, bar), 5)
            local function paint()
                local a = (v - min) / (max - min)
                fill.Size, knob.Position, val.Text = UDim2.fromScale(a, 1), UDim2.fromScale(a, 0.5), tostring(v)
            end
            paint()
            local held
            local function at(x)
                v = math.floor(min + (max - min) * math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1) + 0.5)
                paint()
                C.set(id, v)
            end
            bar.InputBegan:Connect(function(i) if isPress(i) then held = i at(i.Position.X) end end)
            C.connect(UIS.InputChanged, function(i)
                if held and (i == held or i.UserInputType == Enum.UserInputType.MouseMovement) then at(i.Position.X) end
            end)
            C.connect(UIS.InputEnded, function(i) if i == held then held = nil end end)
        end
        -- banner using the game's own models as art
        function card.banner(title2, pickModel)
            local f = row(round(new("Frame", { Size = UDim2.new(1, 0, 0, 64), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ClipsDescendants = true }, body), 8))
            new("UIGradient", { Color = ColorSequence.new(rgb(58, 26, 36), rgb(18, 16, 18)), Rotation = 20 }, f)
            local vp = new("ViewportFrame", { Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.5, 1), BackgroundTransparency = 1, Ambient = rgb(200, 200, 210), LightColor = rgb(255, 255, 255) }, f)
            local cam = new("Camera", { FieldOfView = 30 }, vp)
            vp.CurrentCamera = cam
            text(f, title2, { Position = UDim2.fromOffset(10, 22), TextSize = 17,
                FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic) })
            local shown
            C.loop(3, function()
                local model = pickModel()
                if not model or model == shown then return end
                local was = model.Archivable
                model.Archivable = true
                local copy = model:Clone()
                model.Archivable = was
                if not copy then return end
                for _, d in ipairs(copy:GetDescendants()) do if d:IsA("LuaSourceContainer") then d:Destroy() end end
                for _, t in ipairs(game:GetService("CollectionService"):GetTags(copy)) do game:GetService("CollectionService"):RemoveTag(copy, t) end
                for _, old in ipairs(vp:GetChildren()) do if old:IsA("Model") then old:Destroy() end end
                copy.Parent = vp
                local body = copy:FindFirstChild("HumanoidRootPart")
                local pivot = body and body.CFrame or copy:GetPivot()
                -- aim at the body, so auras and effects cannot shrink the model
                cam.CFrame = CFrame.lookAt(pivot.Position + pivot.LookVector * 10, pivot.Position)
                shown = model
            end)
        end
        function card.radar()
            radar(row(round(new("Frame", { Size = UDim2.new(1, 0, 0, 130), BackgroundColor3 = BG, ClipsDescendants = true }, body), 8)), 75, 62)
        end
        return card
    end
    return page
end

-- pages: Home, Battle, Settings
local Teleport = game:GetService("TeleportService")
local inGame = game.PlaceId == C.GAME_PLACE
local start = os.clock()

local home = UI.page("Main", "Home")
local welcome = home.card(1, "Welcome")
welcome.label("Welcome back, " .. C.me.DisplayName)
if not inGame then welcome.label("Not in the game place. Join the game from the menu, then run this again.") end

local stats = home.card(1, "Stats")
local tile = stats.tiles({ "Level", "Grade", "Technique", "Cursed Energy" })
local quick = home.card(1, "Quick actions")
quick.banner("HOME", function() return C.me.Character end)
quick.buttons({
    { "Rejoin", function() Teleport:TeleportToPlaceInstance(game.PlaceId, game.JobId, C.me) end },
    { "Server hop", function()
        local r = game:GetService("ReplicatedStorage").Titan.Remotes:FindFirstChild("Servers")
        if r then r:FireServer("quick") end
    end },
    { "Watermark", function() UI.pill.Visible = not UI.pill.Visible end },
    { "Map button", function() UI.mapPill.Visible = not UI.mapPill.Visible end },
    { "Unload", C.unload },
})

C.stats = { deaths = 0, loot = 0 }
local session = home.card(2, "This session")
session.button("Stop everything", function()
    for id, set in pairs(UI.toggles) do
        if not string.find(id, "^esp") then set(false) end
    end
end)
local sessionTable = session.table({ "What", "So far", "An hour" })
local status = home.card(2, "Status")
local statusText = status.label("")
home.card(2, "Map").radar()
local firstLevel

local frames, fps = 0, 0
C.connect(game:GetService("RunService").RenderStepped, function() frames = frames + 1 end)
C.loop(1, function()
    fps, frames = frames, 0
    local ok, ping = pcall(function() return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() end)
    local ms = ok and math.floor(ping) or "?"
    UI.water.Text = fps .. " fps  |  " .. tostring(ms) .. " ms"
    statusText.Text = string.format("session %ds\nplayers %d\nplace version %d", math.floor(os.clock() - start),
        #game:GetService("Players"):GetPlayers(), game.PlaceVersion)
    local function s(n) local v = C.attr(n) return v == nil and "?" or tostring(v) end
    tile("Level", s("Level")) tile("Grade", s("Grade")) tile("Technique", s("Technique"))
    tile("Cursed Energy", s("CursedEnergy") .. "/" .. s("MaxCursedEnergy"))
    local hours = math.max(os.clock() - start, 60) / 3600
    local level = tonumber(C.attr("Level"))
    firstLevel = firstLevel or level
    local gained = level and level - firstLevel or 0
    sessionTable({
        { "Minutes", math.floor((os.clock() - start) / 60), "-" },
        { "Levels", gained, math.floor(gained / hours * 10) / 10 },
        { "Deaths", C.stats.deaths, math.floor(C.stats.deaths / hours * 10) / 10 },
        { "Loot taken", C.stats.loot, math.floor(C.stats.loot / hours) },
    })
end)


-- phase 3: combat, farming, priority, stats
if inGame then
    local function isBoss(m) return m:GetAttribute("Boss") ~= nil or m:GetAttribute("BossId") ~= nil end
    local FARMS = {
        boss = { name = "Boss Farm", match = isBoss },
        curseUser = { name = "Curse User Farm", match = function(m) return m:GetAttribute("CurseUserGrade") ~= nil end },
        curse = { name = "Curse Farm", match = function(m) return m:GetAttribute("Curse") == true or m:GetAttribute("CurseGrade") ~= nil end },
        mob = { name = "Mob Farm", match = function(m) return not isBoss(m) end },
    }
    local function find(range, match)
        local _, _, root = C.parts()
        if not root then return end
        local best, bestD = nil, range
        for _, e in ipairs(C.entities()) do
            if not e.player and C.hostile(e.model) and (not match or match(e.model)) then
                local d = (e.root.Position - root.Position).Magnitude
                if d < bestD then best, bestD = e, d end
            end
        end
        return best, root
    end
    local function tap(name)
        C.send(name, true)
        task.wait(0.07)
        C.send(name, false)
    end
    local swinging = false
    local function swing(e, root)
        local offset = e.root.Position - root.Position
        if swinging or C.parrying or offset.Magnitude < 0.1 then return end
        swinging = true
        C.send("M1", true, "Default")
        task.wait(0.07)
        C.send("M1", false, offset.Unit)
        swinging = false
    end
    local function farming()
        for id in pairs(FARMS) do if C.values["farm_" .. id] then return true end end
        return false
    end
    local function every(id, interval, fn)
        C.loop(interval, function() if C.values[id] then fn() end end)
    end
    local function near(range)
        return find(range or C.values.m1Range or 10)
    end

    local battle = UI.page("Main", "Battle")
    C.battle = battle
    local auto = battle.card(1, "Auto M1")
    auto.banner("BATTLE", function() local e = find(500) return e and e.model end)
    auto.toggle("autoM1", "Auto M1 (manual fights)")
    auto.slider("m1Range", "Range (studs)", 4, 20, 10)
    every("autoM1", 0.12, function()
        local e, root = near()
        if e and not farming() then swing(e, root) end
    end)

    local moves = battle.card(2, "Attacks")
    moves.toggle("autoM2", "Auto M2")
    moves.toggle("autoCrit", "Auto Critical")
    moves.toggle("autoExec", "Auto Execute")
    moves.toggle("autoCarry", "Carry knocked enemies")
    every("autoM2", 1.5, function() if near() then tap("M2") end end)
    every("autoCrit", 1.5, function() if near() then tap("Critical") end end)
    every("autoExec", 0.6, function()
        local e = near()
        if e and e.model:GetAttribute("KnockedDown") then tap("Execute") end
    end)
    local carried = setmetatable({}, { __mode = "k" })
    every("autoCarry", 0.6, function()
        local e = near(6)
        if e and e.model:GetAttribute("KnockedDown") and not carried[e.model] and not C.values.autoExec then
            carried[e.model] = true
            tap("Carry")
        end
    end)

    local support = battle.card(2, "Defense and energy")
    support.toggle("block", "Hold Block", function(v) C.send("Block", v) end)
    support.toggle("charge", "Auto Charge")
    support.toggle("draw", "Auto draw weapon")
    local charging = false
    C.loop(0.25, function()
        local now, max = tonumber(C.attr("CursedEnergy")), tonumber(C.attr("MaxCursedEnergy"))
        local want = C.values.charge == true and now ~= nil and max ~= nil and now < max * 0.95 and not near(25)
        if want ~= charging then
            charging = want
            C.send("Charge", want)
        end
    end)
    every("draw", 1.5, function()
        local c = C.parts()
        if c and c:GetAttribute("HasWeapon") ~= true then tap("Weapon") end
    end)
    C.give(function()
        C.send("Block", false)
        C.send("Charge", false)
    end)

    -- saved priority order, repaired if the config is stale
    local order, seen = {}, {}
    for _, id in ipairs(type(C.values.order) == "table" and C.values.order or {}) do
        if FARMS[id] and not seen[id] then seen[id] = true order[#order + 1] = id end
    end
    for _, id in ipairs({ "boss", "curseUser", "curse", "mob" }) do
        if not seen[id] then order[#order + 1] = id end
    end

    local function label(m)
        local h = m:FindFirstChildOfClass("Humanoid")
        local n = m:GetAttribute("BossTitle") or m:GetAttribute("CurseUserName") or m:GetAttribute("KaisenName")
        if n and n ~= "" then return tostring(n) end
        return h and h.DisplayName ~= "" and h.DisplayName or m.Name
    end

    local farm = UI.page("Farm", "Auto Farm")
    local run = farm.card(1, "Farms")
    run.banner("AUTO FARM", function() local e = find(2000) return e and e.model end)
    for _, id in ipairs({ "boss", "curseUser", "curse", "mob" }) do
        run.toggle("farm_" .. id, FARMS[id].name)
    end
    local opts = farm.card(2, "Farm settings")
    -- 4 studs sat inside mob swings. saved configs still on that default get moved out.
    if C.values.farmDist == nil or C.values.farmDist >= 8 then C.set("farmDist", 5) end
    if C.values.farmHeight == nil then C.set("farmHeight", 1) end
    opts.slider("farmDist", "Distance from target", 3, 12, 5)
    opts.slider("farmHeight", "Height offset", -2, 6, 1)
    opts.slider("farmRange", "Search range", 100, 3000, 1000)
    opts.toggle("farmBlock", "Hold block between swings")
    if C.values.farmOrbit == nil then C.values.farmOrbit = true end
    opts.toggle("farmOrbit", "Circle the target")
    local safe = farm.card(1, "Safety")
    safe.slider("farmHp", "Retreat below HP %", 0, 90, 40)
    safe.slider("farmStrong", "Skip enemies over my max HP x", 1, 20, 3)
    safe.button("Save nearby entity scan", function()
        local _, _, root = C.parts()
        if not root or type(writefile) ~= "function" then return end
        local out = {}
        for _, e in ipairs(C.entities()) do
            local d = math.floor((e.root.Position - root.Position).Magnitude)
            local h = e.model:FindFirstChildOfClass("Humanoid")
            local line = label(e.model) .. " | dist " .. d .. " | maxhp " .. math.floor(h.MaxHealth) .. " | player " .. tostring(e.player ~= nil)
            for k, v in pairs(e.model:GetAttributes()) do line = line .. " | " .. k .. "=" .. tostring(v) end
            out[#out + 1] = line
        end
        writefile("calamity_scan.txt", table.concat(out, "\n"))
    end)
    local now = farm.card(2, "Now").tiles({ "Doing", "Target" })

    local prio = farm.card(2, "Priority (tap to move up)")
    local rows = {}
    local function paint()
        for i, b in ipairs(rows) do b.Text = i .. ".  " .. FARMS[order[i]].name end
    end
    for i = 1, #order do
        rows[i] = prio.button("", function()
            if i == 1 then return end
            order[i], order[i - 1] = order[i - 1], order[i]
            C.set("order", order)
            paint()
        end)
    end
    paint()

    local lastCrit, home, retreating, lastHit, standAngle = 0, nil, false, 0, 0
    local prevHp, guarding, nextSwing = nil, false, 0
    local function guard(down)
        if C.parrying then guarding = false return end
        if not C.values.farmBlock then down = false end
        if guarding == down then return end
        guarding = down
        C.send("Block", down)
    end
    C.loop(0.04, function()
        local _, hum = C.parts()
        if hum and prevHp and hum.Health < prevHp - 1.5 then lastHit = os.clock() end
        prevHp = hum and hum.Health
    end)
    C.loop(0.08, function()
        local _, hum, body = C.parts()
        if not body then
            home, retreating, C.farming = nil, false, false
            guard(false)
            return
        end
        if not farming() then home, retreating, C.farming = body.CFrame, false, false end
        home = home or body.CFrame
        C.farming = farming()
        local hp = hum.Health / hum.MaxHealth * 100
        if farming() and hp < (tonumber(C.values.farmHp) or 40) then retreating = true end
        if retreating then
            if hp >= math.max(80, tonumber(C.values.farmHp) or 40) then
                retreating = false
            else
                if (body.Position - home.Position).Magnitude > 4 then
                    body.CFrame = home
                    body.AssemblyLinearVelocity = Vector3.zero
                end
                guard(true)
                now("Doing", "healing")
                now("Target", "-")
                return
            end
        end
        for _, id in ipairs(order) do
            if C.values["farm_" .. id] then
                local limit = hum.MaxHealth * (tonumber(C.values.farmStrong) or 3)
                local e, root = find(tonumber(C.values.farmRange) or 1000, function(m)
                    local h = m:FindFirstChildOfClass("Humanoid")
                    return h ~= nil and h.MaxHealth <= limit and FARMS[id].match(m)
                end)
                if e then
                    now("Doing", FARMS[id].name)
                    now("Target", label(e.model))
                    -- one stable stand point. only snap when off it, so the body can swing.
                    standAngle = (standAngle + (C.values.farmOrbit == false and 0 or 0.05)) % (math.pi * 2)
                    local flat
                    if C.values.farmOrbit == false then
                        local look = e.root.CFrame.LookVector
                        flat = Vector3.new(-look.X, 0, -look.Z)
                    else
                        flat = Vector3.new(math.cos(standAngle), 0, math.sin(standAngle))
                    end
                    if flat.Magnitude < 0.05 then flat = Vector3.new(0, 0, 1) end
                    flat = flat.Unit
                    local dist = tonumber(C.values.farmDist) or 5
                    if os.clock() - lastHit < 0.6 then dist = math.min(dist + 3, 10) end
                    local height = tonumber(C.values.farmHeight) or 1
                    local goal = e.root.Position + flat * dist + Vector3.new(0, height, 0)
                    local off = (root.Position - goal).Magnitude
                    if off > 2 then
                        root.CFrame = CFrame.lookAt(goal, e.root.Position)
                        root.AssemblyLinearVelocity = Vector3.zero
                    else
                        root.CFrame = CFrame.lookAt(root.Position, e.root.Position)
                    end
                    if e.model:GetAttribute("KnockedDown") then
                        guard(false)
                        if os.clock() >= nextSwing then
                            nextSwing = os.clock() + 0.4
                            C.send("Execute", true)
                            task.delay(0.08, function() C.send("Execute", false) end)
                        end
                    elseif not C.parrying and os.clock() >= nextSwing then
                        nextSwing = os.clock() + 0.26
                        guard(false)
                        local look = e.root.Position - root.Position
                        if look.Magnitude > 0.2 then
                            C.send("M1", true, look.Unit)
                            task.delay(0.06, function() C.send("M1", false) end)
                        end
                        if C.values.autoCrit and os.clock() - lastCrit > 1.6 then
                            lastCrit = os.clock()
                            C.send("Critical", true)
                            task.delay(0.08, function() C.send("Critical", false) end)
                        end
                    end
                    return
                end
            end
        end
        now("Doing", farming() and "no target" or "off")
        now("Target", "-")
        guard(false)
    end)

    local statsPage = UI.page("Farm", "Stats")
    local st = statsPage.card(1, "Auto stats")
    st.label("Spends one point every 2s on each enabled stat.")
    for _, name in ipairs({ "Strength", "Defense", "Agility", "Intelligence", "Output" }) do
        st.toggle("stat_" .. name, name)
        every("stat_" .. name, 2, function()
            local r = game:GetService("ReplicatedStorage").Titan.Remotes:FindFirstChild("InvestStat")
            if r then r:InvokeServer(name, 1) end
        end)
    end
end

-- auto parry: block just before a nearby attack animation lands, and learn the timing
if inGame and C.battle then
    local card = C.battle.card(1, "Auto Parry")
    if C.values.parry == nil then C.values.parry = true end
    if C.values.parryRange == nil or C.values.parryRange == 14 then C.set("parryRange", 18) end
    if C.values.parryDelay == nil or C.values.parryDelay == 250 then C.set("parryDelay", 100) end
    card.toggle("parry", "Parry NPCs")
    card.toggle("parryPlayers", "Parry players")
    card.slider("parryRange", "Parry range (studs)", 5, 40, 18)
    card.slider("parryDelay", "Unlearned delay (ms)", 0, 600, 100)
    card.slider("parryLead", "Press early by (ms)", 0, 250, 70)
    card.toggle("dashParry", "Dash on the parry (perfect-dodge step)")
    card.label("Turn parry off and take some hits to learn timings, then turn it on.")

    local timings = type(C.values.timings) == "table" and C.values.timings or {}
    local hooked, last, token = setmetatable({}, { __mode = "k" }), nil, 0
    card.button("Forget learned timings", function()
        table.clear(timings)
        C.set("timings", timings)
    end)

    local ATTACK = { [Enum.AnimationPriority.Action] = true, [Enum.AnimationPriority.Action2] = true,
        [Enum.AnimationPriority.Action3] = true, [Enum.AnimationPriority.Action4] = true }

    local function inRange(e)
        local _, _, root = C.parts()
        return root and e.root.Parent and (e.root.Position - root.Position).Magnitude <= (C.values.parryRange or 18)
    end
    local function onAttack(e, track)
        if track.Looped or not ATTACK[track.Priority] or not track.Animation or not inRange(e) then return end
        local id = track.Animation.AnimationId
        last = { id = id, at = os.clock() }
        local wanted = (e.player and C.values.parryPlayers) or ((not e.player) and (C.values.parry or C.farming))
        if not wanted then return end
        local delayMs = timings[id]
        if delayMs == nil then
            delayMs = tonumber(C.values.parryDelay) or 100
            -- a saved 250ms default lands after the swing. farm uses the fast path until a timing is learned.
            if C.farming and delayMs >= 200 then delayMs = 90 end
        end
        local lead = tonumber(C.values.parryLead) or 70
        task.delay(math.max(0, delayMs - lead) / 1000, function()
            if not C.running or not track.IsPlaying or not inRange(e) or C.values.block then return end
            token = token + 1
            local mine = token
            C.parrying = true
            if (C.farming or C.values.dashParry) and os.clock() - (C.lastFarmDash or 0) > 0.7 then
                C.lastFarmDash = os.clock()
                C.farmSidestep = os.clock()
                C.send("Dash", true)
                task.delay(0.08, function() C.send("Dash", false) end)
            end
            -- rising edge: a block already held by the farm is not a parry
            C.send("Block", false)
            task.wait()
            if not C.running then C.parrying = false return end
            if mine ~= token then return end
            C.send("Block", true)
            task.wait(0.4)
            if mine == token then
                C.send("Block", false)
                C.parrying = false
            end
        end)
    end

    C.loop(0.2, function()
        for _, e in ipairs(C.entities()) do
            local h = e.model:FindFirstChildOfClass("Humanoid")
            local animator = h and h:FindFirstChildOfClass("Animator")
            if animator and not hooked[animator] and (e.player or C.hostile(e.model)) then
                hooked[animator] = true
                C.connect(animator.AnimationPlayed, function(track) onAttack(e, track) end)
            end
        end
    end)

    -- learning: time between an enemy attack starting and your HP dropping
    local health, watched
    C.loop(0.03, function()
        local _, hum = C.parts()
        if hum ~= watched then watched, health = hum, hum and hum.Health return end
        if not hum then return end
        if hum.Health < health - 1 and last and os.clock() - last.at < 1.2 then
            local ms = math.floor((os.clock() - last.at) * 1000)
            local old = timings[last.id]
            timings[last.id] = old and math.floor((old * 3 + ms) / 4) or ms
            C.set("timings", timings)
            last = nil
        end
        health = hum.Health
    end)
    C.give(function() C.send("Block", false) end)
end

-- phase 4: movement (client-side physics on your own character, Sprint over the input packet)
if inGame then
    local Run = game:GetService("RunService")
    local page = UI.page("Main", "Movement")

    local pad = new("Frame", { Size = UDim2.fromOffset(56, 180), Position = UDim2.new(1, -70, 0.3, 0), BackgroundTransparency = 1 }, gui)
    local held = { up = nil, down = nil }
    local function padButton(str, y)
        return btn(pad, str, { Size = UDim2.fromOffset(56, 52), Position = UDim2.fromOffset(0, y), Visible = false, BackgroundTransparency = 0.25 })
    end
    local upButton, downButton, jumpButton = padButton("UP", 0), padButton("DOWN", 60), padButton("JUMP", 120)
    for key, button in pairs({ up = upButton, down = downButton }) do
        button.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then held[key] = i end
        end)
    end
    C.connect(UIS.InputEnded, function(i)
        if held.up == i then held.up = nil end
        if held.down == i then held.down = nil end
    end)

    local changed = setmetatable({}, { __mode = "k" })
    local function restoreCollision()
        for part in pairs(changed) do
            if part.Parent then part.CanCollide = true end
        end
        table.clear(changed)
    end

    local function launch()
        local _, _, root = C.parts()
        if not root or root.Anchored then return end
        local v = root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity = Vector3.new(v.X, C.values.jumpPower, v.Z)
    end
    local lastJump = 0
    local function airJump()
        if not C.values.infJump or C.values.fly or os.clock() - lastJump < 0.25 then return end
        lastJump = os.clock()
        launch()
    end
    C.connect(UIS.JumpRequest, airJump)
    jumpButton.Activated:Connect(airJump)

    -- never restore these two on the next run: loading already airborne or clipping is a trap
    C.values.fly, C.values.noclip = false, false

    local travel = page.card(1, "Travel")
    travel.toggle("speed", "Speed boost")
    travel.slider("speedExtra", "Extra speed (studs/s)", 4, 80, 20)
    travel.toggle("sprint", "Auto sprint")
    travel.toggle("fly", "Fly", function(v)
        upButton.Visible, downButton.Visible = v, v
        if not v then held.up, held.down = nil, nil end
    end)
    travel.slider("flySpeed", "Fly speed (studs/s)", 10, 120, 40)

    local air = page.card(2, "Jumping and walls")
    air.toggle("infJump", "Infinite jump", function(v) jumpButton.Visible = v end)
    air.toggle("jumpBoost", "Jump boost")
    air.slider("jumpPower", "Jump velocity (studs/s)", 30, 200, 70)
    air.toggle("noclip", "Noclip", function(v) if not v then restoreCollision() end end)
    air.label("All defaults are uncalibrated. Tune them in game.")

    C.connect(Run.PreSimulation, function(dt)
        local _, hum, root = C.parts()
        if not root or root.Anchored then return end
        if C.values.fly then
            local move = hum.MoveDirection * C.values.flySpeed
            local lift = ((held.up and 1 or 0) - (held.down and 1 or 0)) * C.values.flySpeed
            -- the gravity term cancels the drop applied during this physics step
            root.AssemblyLinearVelocity = Vector3.new(move.X, lift + workspace.Gravity * dt, move.Z)
        elseif C.values.speed then
            -- added on top of the game's own movement, so WalkSpeed is never overwritten
            root.CFrame = root.CFrame + hum.MoveDirection * C.values.speedExtra * dt
        end
    end)
    C.connect(Run.Stepped, function()
        local char = C.parts()
        if not C.values.noclip or not char then return end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide then
                changed[part] = true
                part.CanCollide = false
            end
        end
    end)

    local hooked = setmetatable({}, { __mode = "k" })
    C.loop(0.5, function()
        local _, hum = C.parts()
        if not hum or hooked[hum] then return end
        hooked[hum] = true
        C.connect(hum.StateChanged, function(_, state)
            if state == Enum.HumanoidStateType.Jumping and C.values.jumpBoost then task.defer(launch) end
        end)
    end)

    local sprinting = false
    C.loop(0.2, function()
        local _, hum = C.parts()
        if not hum then sprinting = false return end
        local want = C.values.sprint == true and hum.MoveDirection.Magnitude > 0.1
        if want ~= sprinting then
            sprinting = want
            C.send("Sprint", want)
        end
    end)

    C.give(function()
        restoreCollision()
        if sprinting then C.send("Sprint", false) end
    end)
end

-- phase 4: ESP (7 categories)
if inGame then
    local HIGHLIGHT_LIMIT, LABEL_LIMIT = 24, 60
    local function isBoss(m) return m:GetAttribute("Boss") ~= nil or m:GetAttribute("BossId") ~= nil end
    local KINDS = {
        { id = "esp_player", name = "Players", color = rgb(90, 180, 255) },
        { id = "esp_boss", name = "Bosses", color = rgb(255, 60, 60) },
        { id = "esp_curseUser", name = "Curse users", color = rgb(255, 140, 50) },
        { id = "esp_curse", name = "Curses", color = rgb(190, 100, 255) },
        { id = "esp_loot", name = "Loot bags", color = rgb(255, 215, 70), tags = { "LootBag" } },
        { id = "esp_object", name = "Cursed objects and orbs", color = rgb(80, 240, 210), tags = { "CursedObject", "CursedOrb" } },
        { id = "esp_health", name = "Health packs", color = rgb(90, 230, 110), tags = { "HealthPack" } },
    }

    local page = UI.page("Main", "ESP")
    local card = page.card(1, "Show")
    for _, kind in ipairs(KINDS) do card.toggle(kind.id, kind.name) end
    local opts = page.card(2, "Options")
    opts.slider("espRange", "Range (studs)", 100, 5000, 1500)
    opts.toggle("espGlow", "Highlight nearest " .. HIGHLIGHT_LIMIT)
    opts.toggle("espDetail", "Level, grade, technique, clan, CE, posture")

    local folder = C.give(new("Folder", { Name = "CalamityESP" }, gui.Parent))
    local shown = {}

    local function anchorOf(o)
        if o:IsA("BasePart") or o:IsA("Attachment") then return o end
        if o:IsA("Model") then
            return o:FindFirstChild("HumanoidRootPart") or o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart", true)
        end
    end
    local function drop(o)
        local v = shown[o]
        if not v then return end
        v.bill:Destroy()
        if v.glow then v.glow:Destroy() end
        shown[o] = nil
    end

    C.loop(0.25, function()
        local _, _, root = C.parts()
        local found, taken = {}, {}
        local function add(o, kind, title)
            if not root or taken[o] or not o:IsDescendantOf(workspace) then return end
            local anchor = anchorOf(o)
            if not anchor then return end
            local position = anchor:IsA("Attachment") and anchor.WorldPosition or anchor.Position
            local dist = (position - root.Position).Magnitude
            if dist <= C.values.espRange then
                taken[o] = true
                found[#found + 1] = { o = o, anchor = anchor, kind = kind, title = title, dist = dist }
            end
        end
        local function health(m)
            local h = m:FindFirstChildOfClass("Humanoid")
            return h and ("  " .. math.floor(h.Health) .. "/" .. math.floor(h.MaxHealth)) or ""
        end

        if C.values.esp_player then
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= C.me and p.Character then add(p.Character, KINDS[1], p.DisplayName .. health(p.Character)) end
            end
        end
        for _, e in ipairs(C.entities()) do
            if not e.player and C.hostile(e.model) then
                local m = e.model
                local index = isBoss(m) and 2 or (m:GetAttribute("CurseUserGrade") ~= nil and 3 or 4)
                if C.values[KINDS[index].id] then
                    local title = m:GetAttribute("BossTitle") or m:GetAttribute("CurseUserName") or m:GetAttribute("KaisenName")
                    if not title or title == "" then title = KINDS[index].name end
                    add(m, KINDS[index], tostring(title) .. health(m))
                end
            end
        end
        for _, kind in ipairs(KINDS) do
            if kind.tags and C.values[kind.id] then
                for _, tag in ipairs(kind.tags) do
                    for _, o in ipairs(Tags:GetTagged(tag)) do add(o, kind, o.Name) end
                end
            end
        end

        table.sort(found, function(a, b) return a.dist < b.dist end)
        local keep = {}
        for i = 1, math.min(#found, LABEL_LIMIT) do
            local f = found[i]
            keep[f.o] = true
            local v = shown[f.o]
            if v and v.kind ~= f.kind then drop(f.o) v = nil end
            if not v then
                local bill = new("BillboardGui", { Size = UDim2.fromOffset(220, 46), AlwaysOnTop = true, ResetOnSpawn = false,
                    StudsOffsetWorldSpace = Vector3.new(0, 3, 0) }, folder)
                local label = text(bill, "", { Size = UDim2.fromScale(1, 1), TextSize = 11, TextColor3 = f.kind.color,
                    TextStrokeTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center })
                v = { bill = bill, label = label, kind = f.kind }
                shown[f.o] = v
            end
            v.bill.Adornee = f.anchor
            local info = math.floor(f.dist) .. " studs"
            if C.values.espDetail and f.o:IsA("Model") then
                local owner = Players:GetPlayerFromCharacter(f.o)
                local function read(n)
                    local x = f.o:GetAttribute(n)
                    if x == nil and owner then x = owner:GetAttribute(n) end
                    return x
                end
                local parts = {}
                for _, pair in ipairs({ { "Level", "Lv " }, { "Grade", "G" }, { "Technique", "" }, { "Clan", "" }, { "CursedEnergy", "CE " }, { "Posture", "Posture " } }) do
                    local x = read(pair[1])
                    if x ~= nil and x ~= "" then parts[#parts + 1] = pair[2] .. tostring(type(x) == "number" and math.floor(x) or x) end
                end
                if #parts > 0 then info = info .. "\n" .. table.concat(parts, " | ") end
            end
            v.label.Text = f.title .. "\n" .. info
            local glow = C.values.espGlow == true and i <= HIGHLIGHT_LIMIT
            if glow and not v.glow then
                v.glow = new("Highlight", { Adornee = f.o:IsA("Attachment") and f.o.Parent or f.o, FillColor = f.kind.color,
                    OutlineColor = f.kind.color, FillTransparency = 0.75, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop }, folder)
            elseif not glow and v.glow then
                v.glow:Destroy()
                v.glow = nil
            end
        end
        for o in pairs(shown) do
            if not keep[o] then drop(o) end
        end
    end)
end

-- phase 4: teleports
-- positions: GameDumpNote, PlaceVersion 1345 for raids and the market. Older shrine numbers stay; the live model wins when it is loaded.
if inGame then
    local V = Vector3.new
    local function shrine(name, x, y, z) return { name, "Map/Setup/Shrines/" .. name, V(x, y, z) } end
    local SHRINES = {
        shrine("JujutsuHigh", -1145, 60, 677), shrine("Kagenuma", 62.5, 0.2, 1200), shrine("Kuchiba", -2741, 24.1, 127),
        shrine("Fuyumine", 1387.6, 44.9, -2311), shrine("Shimonuma", 850, 23.2, -1806), shrine("Tokyo", 615, 0.5, 1115),
        shrine("SouthHills", 1221.8, 24.4, 1562.2), shrine("OldTemple", 151, 24.2, -328.1),
        shrine("NorthRoad", 124.4, 24, 322.7), shrine("SouthRoad", 1059.9, 12.1, 1717.4),
        shrine("EastRoad", 1200, 0, 950), shrine("WestRoad", -658.1, 0.2, 207.2),
        shrine("NorthWoods", -1055.5, 24, -751.4), shrine("WestWoods", -2007.4, 24.5, 90.2),
        shrine("NorthTrail", 391, 40.4, -2179),
    }
    local NPCS = {
        { "Satoru Gojo", "StoryPeople/Satoru Gojo", V(-1187, 63, 640) },
        { "Tomoe", "StoryPeople/Tomoe", V(-1242, 63, 634) },
        { "Ryo Hanabusa", "StoryPeople/Ryo Hanabusa", V(-1360, 63, 681) },
    }
    local SERVICES = {
        { "Weapon shop (Jujutsu High)", "Map/Setup/Shops1129/JujutsuHighWeapons/Keeper", V(-1435, 64.8, 823.2) },
        { "Bank (Jujutsu High)", "Map/Setup/Banks/Bank_JujutsuHigh", V(-1427, 62, 822.3) },
        { "Food (Kagenuma)", "Map/Setup/FoodShops/Kagenuma", V(39.4, 8.7, 1251.1) },
        { "Food (Shimonuma)", "Map/Setup/FoodShops/Shimonuma", V(1766.5, 64.1, 1398.7) },
        { "Food (Fuyumine)", "Map/Setup/FoodShops/Fuyumine", V(3976.2, 58.2, 1574.6) },
        { "Bathhouse (Kagenuma)", "Map/Setup/Bathhouses/Bathhouse_Kagenuma", V(102, 0.8, 798.4) },
        { "Bathhouse (Shimonuma)", "Map/Setup/Bathhouses/Bathhouse_Shimonuma", V(796, 23.6, -1646) },
    }
    -- JournalPins1211b, PlaceVersion 1345
    local RAIDS = {
        { "Ton Room", "", V(850, 95.25, -676) },
        { "Disciplinary Pit", "", V(1540, 83.35, -600) },
        { "Cursed Warehouse", "", V(-1719, 71.95, 607) },
        { "Star Religious Group", "", V(280, -7, -744) },
        { "Finger Bearer", "", V(1204, 44.45, -2370) },
        { "The Pit door", "", V(1470.5, 88.4, -577) },
    }
    local MARKET = {
        { "Fence Nezu", "", V(324, 12.39, -2489) },
        { "Smith Masa", "", V(351.8, 12.44, -2436.76) },
        { "Cook Sumi", "", V(312.4, 13.62, -2510.4) },
        { "Kagemura", "", V(415.43, 13.19, -2490.25) },
        { "Library", "", V(-1810, 75.9, 826.84) },
    }

    local page = UI.page("Main", "Teleports")
    local info = page.card(2, "Teleport status")
    local status = info.label("Ready")

    local back, anchored, ticket = nil, nil, 0
    local function release()
        if anchored and anchored.Parent then anchored.Anchored = false end
        anchored = nil
    end
    C.give(release)

    local function warp(goal, name)
        for _, id in ipairs({ "boss", "curseUser", "curse", "mob" }) do
            if C.values["farm_" .. id] then status.Text = "Turn the farms off first" return end
        end
        local _, _, root = C.parts()
        if not root then status.Text = "No character" return end
        release()
        if root.Anchored then status.Text = "The game has you anchored" return end
        back = root.CFrame
        root.AssemblyLinearVelocity = Vector3.zero
        root.CFrame = goal
        -- hold still while the area streams in, so you do not fall through missing ground
        root.Anchored, anchored = true, root
        ticket = ticket + 1
        local mine = ticket
        task.delay(1.5, function() if mine == ticket then release() end end)
        status.Text = "Went to " .. name
    end
    C.warp = warp
    info.button("Return to previous spot", function()
        if back then warp(back, "previous spot") else status.Text = "Nothing to return to" end
    end)

    local function place(card, spot)
        card.button(spot[1], function()
            local o = workspace
            for part in string.gmatch(spot[2], "[^/]+") do o = o and o:FindFirstChild(part) end
            local position = o and o:IsA("Model") and o:GetPivot().Position
            if not position or position.Magnitude < 1 then position = spot[3] end
            warp(CFrame.new(position + V(4, 5, 0)), spot[1])
        end)
    end
    local shrines = page.card(1, "Shrines")
    for _, spot in ipairs(SHRINES) do place(shrines, spot) end
    local unlocking = false
    C.give(function() unlocking = false end)
    shrines.button("Unlock all shrines (tap again to stop)", function()
        if unlocking then unlocking = false return end
        if type(fireproximityprompt) ~= "function" then status.Text = "Executor has no fireproximityprompt" return end
        unlocking = true
        for _, spot in ipairs(SHRINES) do
            if not unlocking or not C.running then break end
            warp(CFrame.new(spot[3] + V(4, 5, 0)), spot[1])
            task.wait(2.5)
            local o = workspace
            for part in string.gmatch(spot[2], "[^/]+") do o = o and o:FindFirstChild(part) end
            local prompt = o and o:FindFirstChild("Kneel", true)
            if prompt and prompt:IsA("ProximityPrompt") then
                fireproximityprompt(prompt)
                task.wait(prompt.HoldDuration + 1)
            end
        end
        unlocking = false
        status.Text = "Shrine run finished"
    end)
    local npcs = page.card(1, "Story NPCs")
    for _, spot in ipairs(NPCS) do place(npcs, spot) end
    local services = page.card(1, "Shops and services")
    for _, spot in ipairs(SERVICES) do place(services, spot) end
    local raids = page.card(2, "Raids")
    raids.label("From JournalPins1211b on PlaceVersion 1345.")
    for _, spot in ipairs(RAIDS) do place(raids, spot) end
    local market = page.card(2, "Market and library")
    for _, spot in ipairs(MARKET) do place(market, spot) end

    local people = page.card(2, "Players")
    local picked, pickButton = nil, nil
    pickButton = people.button("Pick player (tap to cycle)", function()
        local list = {}
        for _, p in ipairs(Players:GetPlayers()) do if p ~= C.me then list[#list + 1] = p end end
        if #list == 0 then picked, pickButton.Text = nil, "No other players" return end
        picked = list[((table.find(list, picked) or 0) % #list) + 1]
        pickButton.Text = picked.DisplayName
    end)
    people.button("Go to picked player", function()
        local r = picked and picked.Parent and picked.Character and picked.Character:FindFirstChild("HumanoidRootPart")
        if r then warp(r.CFrame * CFrame.new(0, 2, 5), picked.DisplayName) else status.Text = "Player not loaded near you" end
    end)

    local function isBoss(m) return m:GetAttribute("Boss") ~= nil or m:GetAttribute("BossId") ~= nil end
    local function nearest(name, candidates)
        local _, _, root = C.parts()
        if not root then return end
        local best, bestDist = nil, math.huge
        for _, o in ipairs(candidates) do
            if o:IsDescendantOf(workspace) and (o:IsA("Model") or o:IsA("BasePart")) then
                local position = o:IsA("Model") and o:GetPivot().Position or o.Position
                local dist = (position - root.Position).Magnitude
                if dist < bestDist then best, bestDist = position, dist end
            end
        end
        if best then warp(CFrame.new(best + V(0, 5, 4)), name) else status.Text = "No " .. name .. " loaded" end
    end
    local function entities(match)
        local out = {}
        for _, e in ipairs(C.entities()) do
            if not e.player and C.hostile(e.model) and match(e.model) then out[#out + 1] = e.model end
        end
        return out
    end
    local near = page.card(2, "Nearest")
    near.button("Boss", function() nearest("boss", entities(isBoss)) end)
    near.button("Curse user", function()
        nearest("curse user", entities(function(m) return m:GetAttribute("CurseUserGrade") ~= nil end))
    end)
    near.button("Curse", function()
        nearest("curse", entities(function(m) return not isBoss(m) and m:GetAttribute("CurseUserGrade") == nil end))
    end)
    near.button("Loot bag", function() nearest("loot bag", Tags:GetTagged("LootBag")) end)
    near.button("Cursed object", function() nearest("cursed object", Tags:GetTagged("CursedObject")) end)
    near.button("Health pack", function() nearest("health pack", Tags:GetTagged("HealthPack")) end)
end

-- automation whose protocol is visible in the game's own client scripts (src.zip)
if inGame then
    local Remotes = game:GetService("ReplicatedStorage"):WaitForChild("Titan"):WaitForChild("Remotes")
    local function remote(name) return Remotes:FindFirstChild(name) end
    local page = UI.page("Farm", "Automation")

    local loot = page.card(1, "Loot and curses")
    loot.toggle("autoLoot", "Auto loot my bags in reach")
    loot.toggle("autoAbsorb", "Auto absorb curses")
    loot.label("Absorb only does something with the technique that can absorb.")
    local taken = setmetatable({}, { __mode = "k" })
    C.loop(0.5, function()
        local _, _, root = C.parts()
        if not C.values.autoLoot or not root or type(fireproximityprompt) ~= "function" then return end
        local mine = C.me:GetAttribute("MissionWith")
        if type(mine) ~= "number" then mine = C.me.UserId end
        for _, bag in ipairs(Tags:GetTagged("LootBag")) do
            if bag:IsA("Model") and bag:GetAttribute("For") == mine then
                for _, p in ipairs(bag:GetDescendants()) do
                    local at = p:IsA("ProximityPrompt") and p:GetAttribute("LootPrompt") and p.Enabled and p.Parent
                    local position = at and (at:IsA("Attachment") and at.WorldPosition or at:IsA("BasePart") and at.Position)
                    if position and (position - root.Position).Magnitude <= p.MaxActivationDistance then
                        fireproximityprompt(p)
                        if not taken[bag] then taken[bag] = true C.stats.loot = C.stats.loot + 1 end
                    end
                end
            end
        end
    end)
    -- reach 10 studs and gap 1.2 s come from ReplicatedStorage.Titan.CurseFeast
    C.loop(1.2, function()
        local _, _, root = C.parts()
        local r = remote("CurseFeast")
        if not C.values.autoAbsorb or not root or not r then return end
        for _, e in ipairs(C.entities()) do
            if e.model:GetAttribute("Curse") == true and (e.root.Position - root.Position).Magnitude <= 10 then
                r:FireServer("absorb", e.model)
                return
            end
        end
    end)

    local life = page.card(2, "Life and party")
    life.toggle("autoRespawn", "Auto respawn")
    life.toggle("autoParty", "Auto accept party invites")
    local death = remote("DeathCard")
    if death then
        C.connect(death.OnClientEvent, function(kind)
            if kind ~= "Fell" then return end
            C.stats.deaths = C.stats.deaths + 1
            if C.notify then C.notify("Died", "The character fell.") end
            task.delay(4, function()
                if C.running and C.values.autoRespawn then death:FireServer("continue") end
            end)
        end)
    end
    local party = remote("Party")
    if party then
        C.connect(party.OnClientEvent, function(kind, from)
            if kind == "Invited" and type(from) == "number" and C.values.autoParty then party:FireServer("Accept", from) end
        end)
    end

    local money = page.card(2, "Black market")
    local reply = money.label("The server may require you to stand at the vendor.")
    local function sell()
        local r = remote("BlackMarket")
        if not r then reply.Text = "BlackMarket remote missing" return end
        local a, b = r:InvokeServer("sellheads")
        reply.Text = "Server said: " .. tostring(a) .. " " .. tostring(b or "")
    end
    money.button("Sell heads now", sell)
    money.toggle("autoSell", "Auto sell heads (every 60 s)")
    C.loop(60, function() if C.values.autoSell then sell() end end)

    local rest = page.card(1, "Breaks")
    rest.toggle("breaks", "Automatic farm breaks")
    rest.slider("breakEvery", "Farm for (minutes)", 5, 90, 30)
    rest.slider("breakFor", "Rest for (minutes)", 1, 20, 3)
    local since, resting = os.clock(), nil
    C.loop(1, function()
        if resting then
            if os.clock() >= resting.untilTime or not C.values.breaks then
                for _, id in ipairs(resting.ids) do UI.toggles[id](true) end
                since, resting = os.clock(), nil
            end
            return
        end
        local ids = {}
        for _, id in ipairs({ "farm_boss", "farm_curseUser", "farm_curse", "farm_mob" }) do
            if C.values[id] then ids[#ids + 1] = id end
        end
        if not C.values.breaks or #ids == 0 then since = os.clock() return end
        if os.clock() - since >= C.values.breakEvery * 60 then
            for _, id in ipairs(ids) do UI.toggles[id](false) end
            resting = { ids = ids, untilTime = os.clock() + C.values.breakFor * 60 }
        end
    end)
end

-- utility: world visuals, camera, safety, webhook
do
    local Lighting = game:GetService("Lighting")
    local Run = game:GetService("RunService")
    local Http = game:GetService("HttpService")
    local page = UI.page("System", "Utility")

    local see = page.card(1, "World")
    local saved
    local LIGHT = { Brightness = 2, Ambient = rgb(180, 180, 180), OutdoorAmbient = rgb(180, 180, 180), GlobalShadows = false, FogEnd = 1e6 }
    local function unlight()
        if not saved then return end
        for k, v in pairs(saved) do Lighting[k] = v end
        saved = nil
    end
    see.toggle("fullbright", "Fullbright", function(v) if not v then unlight() end end)
    C.loop(0.5, function()
        if not C.values.fullbright then return end
        if not saved then
            saved = {}
            for k in pairs(LIGHT) do saved[k] = Lighting[k] end
        end
        for k, v in pairs(LIGHT) do Lighting[k] = v end
    end)

    local muted = {}
    local function unmute()
        for o in pairs(muted) do o.Enabled = true end
        table.clear(muted)
    end
    see.toggle("fpsBoost", "FPS boost (hide particles)", function(v) if not v then unmute() end end)
    C.loop(5, function()
        if not C.values.fpsBoost then return end
        for _, o in ipairs(workspace:GetDescendants()) do
            if (o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam")) and o.Enabled then
                muted[o] = true
                o.Enabled = false
            end
        end
    end)

    local open = {}
    local function close()
        for p in pairs(open) do p.CanCollide = true end
        table.clear(open)
    end
    see.toggle("veils", "Walk through veils", function(v) if not v then close() end end)
    C.loop(0.5, function()
        if not C.values.veils then return end
        for _, wall in ipairs(Tags:GetTagged("VeilWall")) do
            local list = wall:GetDescendants()
            list[#list + 1] = wall
            for _, p in ipairs(list) do
                if p:IsA("BasePart") and p.CanCollide then open[p] = true p.CanCollide = false end
            end
        end
    end)

    local cam = page.card(1, "Camera")
    cam.toggle("lockOn", "Lock on nearest enemy")
    cam.slider("lockRange", "Lock range (studs)", 10, 200, 60)
    local BIND = "CalamityLockOn"
    Run:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function()
        local _, _, root = C.parts()
        if not C.values.lockOn or not root then return end
        local best, bestD = nil, C.values.lockRange
        for _, e in ipairs(C.entities()) do
            local d = (e.root.Position - root.Position).Magnitude
            if d < bestD and (e.player or C.hostile(e.model)) then best, bestD = e, d end
        end
        local camera = workspace.CurrentCamera
        if best and (best.root.Position - camera.CFrame.Position).Magnitude > 0.1 then
            camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(camera.CFrame.Position, best.root.Position), 0.25)
        end
    end)
    local watching
    local function stopWatching()
        watching = nil
        local _, hum = C.parts()
        if hum then workspace.CurrentCamera.CameraSubject = hum end
    end
    cam.dropdown("spectatePick", "Spectate", function()
        local list = { "Off" }
        for _, p in ipairs(Players:GetPlayers()) do if p ~= C.me then list[#list + 1] = p.Name end end
        return list
    end, "Off", function(name)
        if name == "Off" then stopWatching() return end
        local p = Players:FindFirstChild(name)
        local h = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
        if h then watching = h workspace.CurrentCamera.CameraSubject = h end
    end)
    C.values.spectatePick = nil

    local safety = page.card(2, "Safety")
    safety.toggle("antiAfk", "Anti AFK")
    C.connect(C.me.Idled, function()
        if not C.values.antiAfk then return end
        local user = game:GetService("VirtualUser")
        user:CaptureController()
        user:ClickButton2(Vector2.new())
    end)
    safety.toggle("staffAlert", "Staff alert: stop everything")
    safety.slider("staffRank", "Treat group rank at or above", 2, 255, 200)
    local seen = safety.label("Rank is a guess at who is staff.")
    local function check(p)
        task.spawn(function()
            if p == C.me or not C.values.staffAlert or game.CreatorType ~= Enum.CreatorType.Group then return end
            local ok, rank = pcall(p.GetRankInGroup, p, game.CreatorId)
            if ok and C.running and rank >= C.values.staffRank then
                seen.Text = "Possible staff: " .. p.Name .. " (rank " .. rank .. ")"
                for id, set in pairs(UI.toggles) do
                    if string.find(id, "^farm_") or id == "fly" or id == "noclip" or id == "speed" or string.find(id, "^auto") then set(false) end
                end
            end
        end)
    end
    C.connect(Players.PlayerAdded, check)
    C.loop(30, function() for _, p in ipairs(Players:GetPlayers()) do check(p) end end)

    local hook = page.card(2, "Discord webhook")
    hook.input("webhook", "webhook URL", true)
    local hookStatus = hook.label("Stored in calamity_config.json. Do not share that file.")
    local lastSend = 0
    local function post(title, body)
        local url = C.values.webhook
        local send = (type(request) == "function" and request) or (type(http_request) == "function" and http_request)
        if type(url) ~= "string" or not string.find(url, "^https://[%w%.]*discord%.com/api/webhooks/") then return end
        if not send then hookStatus.Text = "Executor has no HTTP request function" return end
        if os.clock() < lastSend then return end
        lastSend = os.clock() + 5
        task.spawn(function()
            local ok, res = pcall(send, { Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" },
                Body = Http:JSONEncode({ username = "CALAMITY", embeds = { { title = title, description = body, color = 14039634 } } }) })
            local code = ok and res and res.StatusCode
            if code == 429 then lastSend = os.clock() + 60 end
            hookStatus.Text = (code and code < 300) and ("Sent: " .. title) or ("Send failed (" .. tostring(code) .. ")")
        end)
    end
    C.notify = function(title, body) if C.values.hookEvents then post(title, body) end end
    hook.toggle("hookEvents", "Level ups, grade ups, deaths")
    hook.toggle("hookReport", "Session report every 15 min")
    hook.button("Send test", function() post("Test", "Webhook works.") end)
    local level, grade
    C.loop(6, function()
        local l, g = C.attr("Level"), C.attr("Grade")
        if level ~= nil and l ~= level then C.notify("Level up", "Level " .. tostring(l)) end
        if grade ~= nil and g ~= grade then C.notify("Grade change", "Grade " .. tostring(g)) end
        level, grade = l, g
    end)
    local reportAt = os.clock() + 900
    C.loop(10, function()
        if os.clock() < reportAt then return end
        reportAt = os.clock() + 900
        if C.values.hookReport then
            post("Session report", "Level " .. tostring(C.attr("Level")) .. "\nDeaths " .. (C.stats.deaths) .. "\nLoot " .. C.stats.loot)
        end
    end)

    C.give(function()
        Run:UnbindFromRenderStep(BIND)
        unlight() unmute() close()
        if watching then stopWatching() end
    end)
end

-- extras whose protocol is in the client dump or a capture. nothing here invents a remote.
if inGame then
    local Remotes = game:GetService("ReplicatedStorage"):WaitForChild("Titan"):WaitForChild("Remotes")
    local Run = game:GetService("RunService")
    local UIS = game:GetService("UserInputService")
    local TeleportService = game:GetService("TeleportService")
    local function remote(name)
        local r = Remotes:FindFirstChild(name)
        return r
    end

    local page = UI.page("Farm", "Jobs")

    local talk = page.card(1, "Talk, jobs, prompts")
    talk.toggle("autoTalk", "Auto talk (StoryPerson prompts)")
    talk.toggle("autoClan", "Auto take clan work")
    talk.toggle("autoPrompt", "Auto use nearby prompts (gather, sealed, boards)")
    talk.toggle("skipCall", "Skip mission call lines")
    talk.label("Talk uses StoryAct talk + the prompt's StoryPerson. Clan work uses ClanWork take. Skip sends MissionAction go.")
    local prompts = setmetatable({}, { __mode = "k" })
    local function watch(p)
        if p:IsA("ProximityPrompt") then prompts[p] = true end
    end
    for _, p in ipairs(workspace:GetDescendants()) do watch(p) end
    C.connect(workspace.DescendantAdded, watch)
    local talked = {}
    C.loop(1.2, function()
        local _, _, root = C.parts()
        if not root then return end
        if C.values.skipCall and (C.me:GetAttribute("InDialogue") or C.me:GetAttribute("MissionCall")) then
            local r = remote("MissionAction")
            if r then pcall(function() r:FireServer("go") end) end
        end
        local story, clan = remote("StoryAct"), remote("ClanWork")
        for p in pairs(prompts) do
            if p.Parent and p.Enabled then
                local at = p.Parent
                local pos = at:IsA("Attachment") and at.WorldPosition or at:IsA("BasePart") and at.Position
                if pos and (pos - root.Position).Magnitude <= (p.MaxActivationDistance + 2) then
                    if C.values.autoTalk and p:GetAttribute("StoryPrompt") and story then
                        local person = p:GetAttribute("StoryPerson")
                        if type(person) == "string" and not talked[person] then
                            talked[person] = os.clock()
                            pcall(function() story:InvokeServer("talk", person) end)
                            if type(fireproximityprompt) == "function" then pcall(fireproximityprompt, p) end
                        elseif type(person) == "string" and os.clock() - talked[person] > 20 then
                            talked[person] = nil
                        end
                    end
                    if C.values.autoClan and p:GetAttribute("ClanWorkPrompt") and clan then
                        local id = p:GetAttribute("ClanWork")
                        if type(id) == "string" then pcall(function() clan:FireServer("take", id) end) end
                    end
                    if C.values.autoPrompt and type(fireproximityprompt) == "function" and not p:GetAttribute("LootPrompt") then
                        pcall(fireproximityprompt, p)
                    end
                end
            elseif not p.Parent then
                prompts[p] = nil
            end
        end
    end)

    local quest = page.card(2, "Quest turn-in")
    quest.label("Captured shape is StoryAct quest, person|id. Example: isao|oldman.back")
    quest.input("questId", "isao|oldman.back")
    local questReply = quest.label("idle")
    local function turnIn()
        local r, id = remote("StoryAct"), C.values.questId
        if not r or type(id) ~= "string" or id == "" then questReply.Text = "need a quest id" return end
        local ok, a = pcall(function() return r:InvokeServer("quest", id) end)
        questReply.Text = ok and ("server: " .. tostring(a)) or "invoke failed"
    end
    quest.button("Turn in now", turnIn)
    quest.toggle("autoQuest", "Retry that quest every 12s")
    C.loop(12, function() if C.values.autoQuest then turnIn() end end)

    local bounty = page.card(2, "Bounty")
    bounty.toggle("autoBounty", "Take the nearest board bounty")
    bounty.label("BountyTake InvokeServer(id, me). id comes off the board prompt.")
    C.loop(3, function()
        if not C.values.autoBounty then return end
        local r = remote("BountyTake")
        local _, _, root = C.parts()
        if not r or not root then return end
        local best, bestD
        for p in pairs(prompts) do
            if p.Parent and p:GetAttribute("BountyPrompt") then
                local at = p.Parent
                local pos = at:IsA("Attachment") and at.WorldPosition or at:IsA("BasePart") and at.Position
                local id = tonumber(p:GetAttribute("Bounty")) or tonumber(p.Parent:GetAttribute("Bounty"))
                if pos and id and (pos - root.Position).Magnitude < (bestD or 30) then best, bestD = id, (pos - root.Position).Magnitude end
            end
        end
        if best then pcall(function() r:InvokeServer(best, "me") end) end
    end)

    local life = page.card(1, "Eat, chant, ability")
    life.toggle("autoEat", "Eat when under 70% HP")
    life.input("eatItem", "onigiri")
    life.label("UseItem InvokeServer(item id). onigiri and ramen are in the item list.")
    C.loop(4, function()
        if not C.values.autoEat then return end
        local _, hum = C.parts()
        local r = remote("UseItem")
        if not hum or not r or hum.Health / hum.MaxHealth >= 0.7 then return end
        pcall(function() r:InvokeServer(C.values.eatItem ~= "" and C.values.eatItem or "onigiri") end)
    end)
    life.toggle("autoChant", "Auto finish veil and clash chants")
    life.label("Server sends the token on VeilChant / ClashChant. We fire it back with the keys.")
    local function hookChant(name)
        local r = remote(name)
        if not r or not r.OnClientEvent then return end
        C.connect(r.OnClientEvent, function(token, keys)
            if not C.values.autoChant or type(token) ~= "string" or type(keys) ~= "table" then return end
            local word = table.concat(keys)
            pcall(function() r:FireServer(token, true, word) end)
        end)
    end
    hookChant("VeilChant")
    hookChant("ClashChant")
    life.toggle("autoAbility", "Auto ability while a farm is on")
    life.slider("abilityEvery", "Ability every (s)", 2, 15, 6)
    life.label("One slot. Capture was Ability down as a table, plus an empty table. Not ultimates.")
    local lastAbility = 0
    C.loop(0.5, function()
        if not C.values.autoAbility or not C.farming then return end
        if os.clock() - lastAbility < (tonumber(C.values.abilityEvery) or 6) then return end
        lastAbility = os.clock()
        local net = game:GetService("ReplicatedStorage"):FindFirstChild("Networking")
        net = net and net:FindFirstChild("Networker")
        net = net and net:FindFirstChild("RemoteEvent")
        if not net then return end
        -- 0x03, len 7, "Ability", down, 0x0D  — the captured press. 0x0D is the table tag, not the nil tag.
        local press = buffer.fromstring(string.char(3, 7) .. "Ability" .. string.char(1, 13))
        local release = buffer.fromstring(string.char(3, 7) .. "Ability" .. string.char(0, 13))
        pcall(function() net:FireServer(press, {}) end)
        task.delay(0.08, function() pcall(function() net:FireServer(release, {}) end) end)
    end)

    local net = page.card(2, "Servers and safety")
    net.button("Fresh server", function()
        local r = remote("Servers")
        if r then r:FireServer("fresh") end
    end)
    net.button("Open server list", function()
        local r = remote("Servers")
        if r then r:FireServer("list") end
    end)
    net.toggle("autoRejoin", "Rejoin if teleport fails or you sit dead")
    local gone = 0
    C.connect(C.me.OnTeleport, function(state)
        if C.values.autoRejoin and state == Enum.TeleportState.Failed then
            task.delay(3, function()
                if C.running then pcall(function() TeleportService:Teleport(game.PlaceId, C.me) end) end
            end)
        end
    end)
    C.loop(5, function()
        if not C.values.autoRejoin then gone = 0 return end
        if C.parts() then gone = 0 return end
        gone = gone + 5
        if gone >= 25 then
            gone = 0
            pcall(function() TeleportService:Teleport(game.PlaceId, C.me) end)
        end
    end)
    net.toggle("huntedAlert", "Alert if a hunted / wanted attribute lands")
    local warned = {}
    C.loop(2, function()
        if not C.values.huntedAlert then return end
        for _, key in ipairs({ "Hunted", "hunted", "Wanted", "wanted", "Bounty" }) do
            local v = C.attr(key)
            if v ~= nil and v ~= false and v ~= 0 and not warned[key] then
                warned[key] = true
                if C.notify then C.notify("Hunted", key .. " = " .. tostring(v)) end
            elseif v == nil or v == false then
                warned[key] = nil
            end
        end
    end)

    local see = page.card(1, "Camera")
    see.toggle("freecam", "Freecam (WASD, shift fast, Q down, E up)")
    see.slider("freecamSpeed", "Freecam speed", 10, 200, 48)
    see.toggle("xray", "X-ray entities through walls")
    local camState
    local function stopCam()
        if not camState then return end
        camState.conn:Disconnect()
        workspace.CurrentCamera.CameraType = camState.kind
        local _, hum = C.parts()
        if hum then workspace.CurrentCamera.CameraSubject = hum end
        UIS.MouseBehavior = Enum.MouseBehavior.Default
        camState = nil
    end
    C.give(stopCam)
    C.loop(0.2, function()
        if C.values.freecam and not camState then
            local camera = workspace.CurrentCamera
            camState = { kind = camera.CameraType, cf = camera.CFrame, conn = nil }
            camera.CameraType = Enum.CameraType.Scriptable
            local pitch, yaw = 0, 0
            camState.conn = Run.RenderStepped:Connect(function(dt)
                if not C.values.freecam then return end
                local look = UIS:GetMouseDelta()
                yaw = yaw - look.X * 0.004
                pitch = math.clamp(pitch - look.Y * 0.004, -1.4, 1.4)
                local speed = (tonumber(C.values.freecamSpeed) or 48) * (UIS:IsKeyDown(Enum.KeyCode.LeftShift) and 3 or 1)
                local move = Vector3.zero
                if UIS:IsKeyDown(Enum.KeyCode.W) then move = move + Vector3.new(0, 0, -1) end
                if UIS:IsKeyDown(Enum.KeyCode.S) then move = move + Vector3.new(0, 0, 1) end
                if UIS:IsKeyDown(Enum.KeyCode.A) then move = move + Vector3.new(-1, 0, 0) end
                if UIS:IsKeyDown(Enum.KeyCode.D) then move = move + Vector3.new(1, 0, 0) end
                if UIS:IsKeyDown(Enum.KeyCode.E) then move = move + Vector3.new(0, 1, 0) end
                if UIS:IsKeyDown(Enum.KeyCode.Q) then move = move + Vector3.new(0, -1, 0) end
                local cf = CFrame.new(camState.cf.Position) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
                if move.Magnitude > 0 then cf = cf + cf:VectorToWorldSpace(move.Unit) * speed * dt end
                camState.cf = cf
                camera.CFrame = cf
                UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
            end)
        elseif not C.values.freecam and camState then
            stopCam()
        end
    end)
    local xrayed = {}
    local function clearXray()
        for h in pairs(xrayed) do if h.Parent then h:Destroy() end end
        table.clear(xrayed)
    end
    C.give(clearXray)
    C.loop(0.4, function()
        if not C.values.xray then clearXray() return end
        local live = {}
        for _, e in ipairs(C.entities()) do
            live[e.model] = true
            if not xrayed[e.model] then
                local h = Instance.new("Highlight")
                h.Name = "CalamityXray"
                h.Adornee = e.model
                h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                h.FillColor = e.player and rgb(90, 180, 255) or rgb(255, 70, 70)
                h.FillTransparency = 0.55
                h.OutlineTransparency = 0.2
                h.Parent = e.model
                xrayed[e.model] = h
            end
        end
        for model, h in pairs(xrayed) do
            if not live[model] then h:Destroy() xrayed[model] = nil end
        end
    end)

    local buy = page.card(2, "Buy, craft, hotbar")
    buy.label("WeaponShop is buy / wear / mend plus an item id. FoodShop buy is shop, item, count. Shops: kagenuma, shimonuma, fuyumine, kuchiba. Crafting make is id, count. plus is id.")
    buy.input("buyId", "item id")
    buy.input("foodShop", "kagenuma")
    buy.slider("buyCount", "Count", 1, 10, 1)
    local buyReply = buy.label("idle")
    local function shopCall(which, ...)
        local r = remote(which)
        if not r then buyReply.Text = which .. " missing" return end
        local args = { ... }
        local ok, a = pcall(function() return r:InvokeServer(table.unpack(args)) end)
        buyReply.Text = ok and (which .. ": " .. tostring(a)) or (which .. " failed")
    end
    buy.button("Buy weapon or gear", function() shopCall("WeaponShop", "buy", C.values.buyId) end)
    buy.button("Wear it", function() shopCall("WeaponShop", "wear", C.values.buyId) end)
    buy.button("Mend it", function() shopCall("WeaponShop", "mend", C.values.buyId) end)
    buy.button("Buy food", function()
        shopCall("FoodShop", "buy", C.values.foodShop ~= "" and C.values.foodShop or "kagenuma", C.values.buyId, tonumber(C.values.buyCount) or 1)
    end)
    buy.button("Craft make", function() shopCall("Crafting", "make", C.values.buyId, tonumber(C.values.buyCount) or 1) end)
    buy.button("Craft plus", function() shopCall("Crafting", "plus", C.values.buyId) end)
    buy.slider("hotbarSlot", "Hotbar slot", 1, 8, 1)
    buy.button("Put item on that hotbar slot", function()
        shopCall("SetHotbar", C.values.buyId, tonumber(C.values.hotbarSlot) or 1)
    end)

    local sense = page.card(1, "Sense and raids")
    sense.toggle("sensePing", "Cursed sense ping")
    sense.label("HeightenedSenses FireServer, no args. The client fires it while tracking with no energy.")
    C.loop(3, function()
        if not C.values.sensePing then return end
        local r = remote("HeightenedSenses")
        if r then pcall(function() r:FireServer() end) end
    end)
    sense.button("Raid ready", function()
        local r = remote("Raids")
        if r then r:FireServer("Ready") buyReply.Text = "Raids Ready sent" end
    end)
    sense.input("trailId", "sense trail id")
    sense.button("Follow sense trail", function()
        local r, id = remote("SenseTrail"), C.values.trailId
        if r and type(id) == "string" and id ~= "" then
            local ok, a = pcall(function() return r:InvokeServer("follow", id) end)
            buyReply.Text = ok and ("trail: " .. tostring(a)) or "trail failed"
        end
    end)
end

-- Zero Hub shaped pages. calls from the client and the journal, not guesses.
-- boss doors: ReplicatedStorage.Titan.Journal Bosses[].Door
-- Challenge:FireServer("Ready"), Servers:FireServer("quick"|"fresh"|"code")
-- BossRoom:FireServer({K="Answer", Id=id, Yes=true}) and {K="Done", Id=id}
if inGame then
    local Players = game:GetService("Players")
    local V = Vector3.new

    local function remote(name)
        local t = game:GetService("ReplicatedStorage"):FindFirstChild("Titan")
        local r = t and t:FindFirstChild("Remotes")
        return r and r:FindFirstChild(name)
    end
    local function isBoss(m) return m:GetAttribute("Boss") ~= nil or m:GetAttribute("BossId") ~= nil end

    -- Door is the journal pin. Path is the streamed marker. path wins when it is loaded.
    local BOSSES = {
        { id = "yuta", name = "Yuta Okkotsu", path = "Map/Setup/ChallengeGrounds/Yuta", door = V(152, 5, 2342) },
        { id = "toji", name = "Toji Fushiguro", path = "Map/Setup/ChallengeGrounds/Toji", door = V(-626, 4, -146) },
        { id = "choso", name = "Choso", path = "Map/Setup/ChallengeGrounds/Choso", door = V(1271, 26, 2228) },
        { id = "naoya", name = "Naoya Zenin", path = "Map/Setup/ChallengeGrounds/Naoya", door = V(942, 99, -665) },
        { id = "higuruma", name = "Hiromi Higuruma", path = "Map/Setup/ChallengeGrounds/HigurumaBath", door = V(-2869, 29, -306) },
        { id = "megumi", name = "Megumi Fushiguro", path = "Map/Setup/ChallengeGrounds/MegumiSeat", door = V(1204, 44, -2224) },
        { id = "hanami", name = "Hanami", path = "Map/Setup/ChallengeGrounds/Hanami", door = V(-2855, 30, 524) },
        { id = "jogo", name = "Jogo", path = "Map/Setup/ChallengeGrounds/Jogo", door = V(850, 30, -2404) },
        { id = "meimei", name = "Mei Mei", path = "Map/Setup/ChallengeGrounds/MeiMei", door = V(1236, 39, -2886) },
        { id = "maki", name = "Maki Zenin", path = "Map/Setup/ChallengeGrounds/Maki", door = V(-1560, 26.7, -206) },
        { id = "gojo", name = "Satoru Gojo", path = "Map/Setup/ChallengeGrounds/GojoWait", door = V(-1187, 63, 640) },
        { id = "sukuna", name = "Ryomen Sukuna", path = "Map/Setup/ChallengeGrounds/Sukuna", door = V(1640, 62, -2838) },
    }
    local picked = BOSSES[1]

    local function marker(boss)
        local o = workspace
        for part in string.gmatch(boss.path, "[^/]+") do o = o and o:FindFirstChild(part) end
        if o and (o:IsA("Model") or o:IsA("BasePart")) then
            return o:IsA("Model") and o:GetPivot().Position or o.Position
        end
        return boss.door
    end
    local function nearPlayer(pos)
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= C.me and p.Character then
                local r = p.Character:FindFirstChild("HumanoidRootPart")
                if r and (r.Position - pos).Magnitude < 50 then return true end
            end
        end
    end
    local function firePrompts(pos, names)
        if type(fireproximityprompt) ~= "function" then return end
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("ProximityPrompt") and d.Enabled then
                local hit = false
                local low = string.lower(d.Name .. " " .. (d.ActionText or ""))
                for _, n in ipairs(names) do if string.find(low, n, 1, true) then hit = true break end end
                if hit then
                    local parent = d.Parent
                    local p = parent and (parent:IsA("BasePart") and parent.Position or parent:IsA("Model") and parent:GetPivot().Position)
                    if p and (p - pos).Magnitude < 40 then pcall(fireproximityprompt, d) end
                end
            end
        end
    end

    local page = UI.page("Farm", "Boss Run")
    local run = page.card(1, "Boss run")
    run.label("Warps to the journal door, fires the Challenge prompt, then Challenge Ready. Farm kills it. Remnant prompts get fired after.")
    local bossButton
    bossButton = run.button("Boss: " .. picked.name, function()
        local i = 1
        for n, b in ipairs(BOSSES) do if b == picked then i = n break end end
        picked = BOSSES[i % #BOSSES + 1]
        bossButton.Text = "Boss: " .. picked.name
        C.set("bossPick", picked.id)
    end)
    run.toggle("bossRun", "Boss run")
    run.toggle("bossSkipBusy", "Skip if another player is there")
    run.toggle("bossLoot", "Loot the remnant")
    run.toggle("bossHop", "Hop server after the remnant")
    local status = run.label("idle")

    local hopped = false
    C.loop(2, function()
        if not C.values.bossRun then status.Text = "off" return end
        if UI.toggles.farm_boss then UI.toggles.farm_boss(true) end
        local pos = marker(picked)
        if not pos then status.Text = picked.name .. " has no door" return end
        if C.values.bossSkipBusy and nearPlayer(pos) then status.Text = "someone is already there" return end
        local _, _, root = C.parts()
        if not root then return end
        local bossNear = false
        for _, e in ipairs(C.entities()) do
            if not e.player and isBoss(e.model) and (e.root.Position - root.Position).Magnitude < 200 then bossNear = true break end
        end
        if bossNear then hopped = false status.Text = "fighting " .. picked.name return end
        if C.values.bossLoot then firePrompts(root.Position, { "remnant", "seal", "claim", "loot" }) end
        if (root.Position - pos).Magnitude > 30 then
            if C.warp then C.warp(CFrame.new(pos + V(0, 6, 8)), picked.name) end
            status.Text = "going to " .. picked.name
            return
        end
        firePrompts(pos, { "challenge" })
        local ch = remote("Challenge")
        if ch then pcall(function() ch:FireServer("Ready") end) end
        status.Text = "challenged " .. picked.name
        if C.values.bossHop and not hopped then
            hopped = true
            task.delay(30, function()
                if not C.values.bossRun or not C.values.bossHop then return end
                local s = remote("Servers")
                if s then s:FireServer("quick") end
            end)
        end
    end)

    local servers = UI.page("Farm", "Servers")
    local hop = servers.card(1, "Hop")
    hop.label("Servers remote. quick is a public hop. fresh is a private server of your own. code joins one.")
    hop.button("Hop server", function()
        local s = remote("Servers")
        if s then s:FireServer("quick") end
    end)
    hop.button("New private server", function()
        local s = remote("Servers")
        if s then s:FireServer("fresh") end
    end)
    hop.input("serverCode", "private code")
    hop.button("Join by code", function()
        local s, code = remote("Servers"), C.values.serverCode
        if s and type(code) == "string" and code ~= "" then s:FireServer("code", code) end
    end)

    -- combat paths that exist. insta kill has no damage remote in the dump.
    local combat = C.battle and C.battle.card(2, "Zero Hub combat")
    if combat then
        combat.label("Perma block holds Block. Auto skills fires each hotbar name as an input. No stun clears busy and state locally. Chokeout fires the remote plus Execute on a downed target. Insta kill is not here. there is no damage call in the dump.")
        combat.toggle("permaBlock", "Perma block", function(v) C.send("Block", v) end)
        combat.toggle("autoSkills", "Auto skills")
        combat.toggle("noStun", "No stun")
        combat.toggle("autoChoke", "Auto chokeout and execute")
    end

    C.loop(0.4, function()
        if C.values.noStun then
            local c = C.me.Character
            if c then
                pcall(function() c:SetAttribute("busy", false) end)
                pcall(function() c:SetAttribute("state", "neutral") end)
            end
        end
        if C.values.autoSkills then
            local list = C.attr("Hotbar") or C.attr("SkillList")
            if type(list) == "string" then
                local ok, decoded = pcall(function() return game:GetService("HttpService"):JSONDecode(list) end)
                list = ok and decoded or nil
            end
            if type(list) == "table" then
                for _, s in ipairs(list) do
                    local name = type(s) == "string" and s or (type(s) == "table" and s.name)
                    if type(name) == "string" and name ~= "" then
                        C.send(name, true)
                        task.delay(0.15, function() C.send(name, false) end)
                    end
                end
            end
        end
        if C.values.autoChoke then
            local _, _, root = C.parts()
            if not root then return end
            for _, e in ipairs(C.entities()) do
                if not e.player and (e.root.Position - root.Position).Magnitude < 12 then
                    local down = e.model:GetAttribute("KnockedDown") or e.model:GetAttribute("Downed")
                    local choke = e.model:GetAttribute("Chokeout")
                    if down or choke then
                        C.send("Execute", true)
                        task.delay(0.2, function() C.send("Execute", false) end)
                        local r = remote("Chokeout")
                        if r then
                            pcall(function() r:FireServer() end)
                            pcall(function() r:FireServer(e.model) end)
                        end
                        break
                    end
                end
            end
        end
    end)

    -- party boss invites. BossRoom sends {K="Ask", Id=...}. answering Yes joins.
    local bossRoom = remote("BossRoom")
    if bossRoom then
        C.connect(bossRoom.OnClientEvent, function(payload)
            if type(payload) ~= "table" or not C.values.bossRun then return end
            if payload.K == "Ask" and payload.Id then
                bossRoom:FireServer({ K = "Answer", Id = payload.Id, Yes = true })
            elseif payload.K == "Cutscene" and payload.Id then
                bossRoom:FireServer({ K = "Done", Id = payload.Id })
            end
        end)
    end
end

-- progression. phone jobs, veil, shrine kneel, raid ready. only calls in the client.
if inGame then
    local function remote(name)
        local t = game:GetService("ReplicatedStorage"):FindFirstChild("Titan")
        local r = t and t:FindFirstChild("Remotes")
        return r and r:FindFirstChild(name)
    end

    local page = UI.page("Farm", "Progress")
    local jobs = page.card(1, "Phone jobs")
    jobs.label("Grade XP comes from sorcerer work. Clock in at Jujutsu Tech, then this sends MissionAction go, answer and ready.")
    jobs.toggle("autoJob", "Auto job")
    jobs.toggle("autoVeil", "Raise veil when nothing is nearby")
    jobs.toggle("autoKneel", "Kneel at a shrine when close")
    jobs.toggle("autoRaidReady", "Raid ready")
    local status = jobs.label("idle")

    local function fireJob(action)
        local r = remote("MissionAction")
        if r then pcall(function() r:FireServer(action) end) end
    end

    C.loop(3, function()
        if not C.values.autoJob then return end
        fireJob("go")
        fireJob("answer")
        fireJob("ready")
        status.Text = "job actions sent"
    end)

    C.loop(4, function()
        if C.values.autoVeil and not C.farming then
            local _, _, root = C.parts()
            if root then
                local near = false
                for _, e in ipairs(C.entities()) do
                    if not e.player and C.hostile(e.model) and (e.root.Position - root.Position).Magnitude < 80 then near = true break end
                end
                if not near then
                    C.send("Veil", true)
                    task.delay(0.15, function() C.send("Veil", false) end)
                    status.Text = "veil"
                end
            end
        end
        if C.values.autoKneel and type(fireproximityprompt) == "function" then
            local _, _, root = C.parts()
            if root then
                for _, d in ipairs(workspace:GetDescendants()) do
                    if d:IsA("ProximityPrompt") and d.Enabled and string.find(string.lower(d.Name .. (d.ActionText or "")), "kneel", 1, true) then
                        local p = d.Parent
                        local pos = p and (p:IsA("BasePart") and p.Position or p:IsA("Model") and p:GetPivot().Position)
                        if pos and (pos - root.Position).Magnitude < 12 then
                            pcall(fireproximityprompt, d)
                            status.Text = "knelt"
                            break
                        end
                    end
                end
            end
        end
        if C.values.autoRaidReady then
            local r = remote("Raids")
            if r then r:FireServer("Ready") status.Text = "raid ready" end
        end
    end)

    local skills = page.card(2, "Skills in farm")
    skills.label("Fires each hotbar name as an input while a farm is on. Output gates the moves. spend it at the shrine.")
    skills.toggle("farmSkills", "Use hotbar skills while farming")
    C.loop(1.2, function()
        if not C.values.farmSkills or not C.farming then return end
        local list = C.attr("Hotbar")
        if type(list) == "string" then
            local ok, decoded = pcall(function() return game:GetService("HttpService"):JSONDecode(list) end)
            list = ok and decoded or nil
        end
        if type(list) ~= "table" then return end
        for _, s in ipairs(list) do
            local name = type(s) == "string" and s or (type(s) == "table" and s.name)
            if type(name) == "string" and name ~= "" then
                C.send(name, true)
                task.delay(0.12, function() C.send(name, false) end)
            end
        end
    end)
end

-- settings page, loaded last
do
local settings = UI.page("System", "Settings")
local cfg = settings.card(1, "Config")
cfg.label("Toggles and sliders save to calamity_config.json and restore on next run.")
cfg.button("Unload", C.unload)
home.show()
end
