-- CALAMITY capture. run this, do the thing, send calamity_capture.txt back.
-- hooks namecall so FireServer / InvokeServer args get logged. does not change the game.
local Http = game:GetService("HttpService")
local Players = game:GetService("Players")
local Tags = game:GetService("CollectionService")
local log, seen = {}, {}

local function note(line)
    log[#log + 1] = string.format("[%.1f] %s", os.clock(), line)
    print(line)
    if #log > 5000 then table.remove(log, 1) end
    if type(writefile) == "function" then
        pcall(writefile, "calamity_capture.txt", table.concat(log, "\n"))
    end
end

local function pack(...)
    local n = select("#", ...)
    local parts = {}
    for i = 1, n do
        local v = select(i, ...)
        local ok, s = pcall(function()
            if typeof(v) == "buffer" and type(buffer) == "table" and buffer.tostring then
                local raw = buffer.tostring(v)
                local hex = {}
                for c in string.gmatch(raw, ".") do hex[#hex + 1] = string.format("%02x", string.byte(c)) end
                return "buf[" .. table.concat(hex, " ") .. "]"
            end
            if typeof(v) == "Instance" then return v:GetFullName() end
            if type(v) == "table" then return Http:JSONEncode(v) end
            return tostring(v)
        end)
        parts[i] = ok and s or typeof(v)
    end
    return table.concat(parts, " | ")
end

note("capture on. PlaceId " .. game.PlaceId .. " PlaceVersion " .. game.PlaceVersion)

if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
    local old
    old = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" then
            if self:IsA("RemoteEvent") or self:IsA("RemoteFunction") then
                note(method .. " " .. self:GetFullName() .. " :: " .. pack(...))
            end
        end
        return old(self, ...)
    end)
    note("namecall hook on")
else
    note("no hookmetamethod. remotes will not be logged. dump still runs.")
end

local function dumpWorld()
    note("--- remotes ---")
    for _, d in ipairs(game:GetDescendants()) do
        if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
            note(d.ClassName .. " " .. d:GetFullName())
        end
    end
    note("--- prompts ---")
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") then
            local p = d.Parent
            local pos = p and (p:IsA("BasePart") and p.Position or p:IsA("Model") and p:GetPivot().Position)
            note(string.format("PROMPT %s | %s | %s", d:GetFullName(), d.ActionText, pos and tostring(pos) or "?"))
        end
    end
    note("--- bosses and entities ---")
    for _, m in ipairs(Tags:GetTagged("Entity")) do
        if m:IsA("Model") then
            local bits = { m:GetFullName() }
            for k, v in pairs(m:GetAttributes()) do bits[#bits + 1] = k .. "=" .. tostring(v) end
            note("ENTITY " .. table.concat(bits, " | "))
        end
    end
    note("--- challenge grounds ---")
    local g = workspace:FindFirstChild("Map")
    g = g and g:FindFirstChild("Setup")
    g = g and g:FindFirstChild("ChallengeGrounds")
    if g then
        for _, c in ipairs(g:GetChildren()) do
            local pos = c:IsA("Model") and c:GetPivot().Position or c:IsA("BasePart") and c.Position
            note("GROUND " .. c.Name .. " " .. tostring(pos))
        end
    else
        note("ChallengeGrounds not loaded")
    end
    note("--- player attributes ---")
    local me = Players.LocalPlayer
    for k, v in pairs(me:GetAttributes()) do note("ME " .. k .. "=" .. tostring(v)) end
    if me.Character then
        for k, v in pairs(me.Character:GetAttributes()) do note("CHAR " .. k .. "=" .. tostring(v)) end
    end
    note("--- dump done. now challenge a boss, hop, chokeout, insta, and send the file ---")
end

task.defer(dumpWorld)
game:GetService("UserInputService").InputBegan:Connect(function(i, g)
    if g then return end
    if i.KeyCode == Enum.KeyCode.RightShift then dumpWorld() end
end)
note("RightShift dumps the world again")
