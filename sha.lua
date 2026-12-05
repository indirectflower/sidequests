-- matchahook lite (Rivals): aimbot + player esp + fly, Linoria UI
-- aimbot / esp / overlay code is ported from the original matchahook engine
local SCRIPT_URL = "https://raw.githubusercontent.com/indirectflower/sidequests/refs/heads/main/sha.lua"

local genv = (getgenv and getgenv()) or _G
if genv.MH_Unload then pcall(genv.MH_Unload) end
if genv.MH_Autoload == nil then genv.MH_Autoload = true end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace        = workspace
local Camera           = workspace.CurrentCamera
local conns = {}
local function track(c) conns[#conns + 1] = c; return c end
track(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function() Camera = workspace.CurrentCamera end))

local lp = Players.LocalPlayer
while not lp do task.wait(); lp = Players.LocalPlayer end
repeat task.wait() until game:IsLoaded()
local t0 = tick()
while not lp:FindFirstChild("PlayerScripts") and tick() - t0 < 5 do task.wait() end

-- ============================================================
-- Rivals modules (same loader the original used)
-- ============================================================
local Rivals = {}
local function waitModule(root, names, timeout)
    local obj = root
    for _, n in ipairs(names) do
        if not obj then return nil end
        local ok, child = pcall(function() return obj:WaitForChild(n, timeout or 2) end)
        obj = ok and child or nil
    end
    return obj
end
local function safeRequire(inst, timeout)
    if not inst then return nil end
    local start = tick()
    while tick() - start < (timeout or 5) do
        local ok, res = pcall(require, inst)
        if ok then return res end
        task.wait(0.2)
    end
end
task.spawn(function()
    local ps = lp:FindFirstChild("PlayerScripts")
    if ps then
        Rivals.Fighter = safeRequire(waitModule(ps, { "Controllers", "FighterController" }), 5)
    end
end)

-- ============================================================
-- screenDraw: frame-based Drawing replacement (from the original)
-- Transparency here means opacity (1 = solid), like the original
-- ============================================================
local screenDraw
do
    local CoreGui = game:GetService("CoreGui")
    local gui, pools, zc = nil, {}, 0
    local FONT_MAP = {
        [0] = Enum.Font.Gotham, [1] = Enum.Font.SourceSans, [2] = Enum.Font.GothamMedium,
        [3] = Enum.Font.Code, [4] = Enum.Font.GothamBold, [5] = Enum.Font.SourceSansBold,
    }
    local BLACK = Color3.new(0, 0, 0)
    local function op(t) return 1 - (t or 1) end
    local function getGui()
        if gui and gui.Parent then return gui end
        local g = Instance.new("ScreenGui")
        g.Name = "mh_overlay"; g.IgnoreGuiInset = true; g.ResetOnSpawn = false
        g.DisplayOrder = 100000; g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        local ok = pcall(function() g.Parent = (gethui and gethui()) or CoreGui end)
        if not ok or not g.Parent then pcall(function() g.Parent = lp:FindFirstChildOfClass("PlayerGui") end) end
        gui = g
        return g
    end
    local function build(kind)
        if kind == "Square" then
            local f = Instance.new("Frame")
            f.BorderSizePixel = 0; f.BackgroundTransparency = 1; f.Visible = false
            local st = Instance.new("UIStroke")
            st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            st.LineJoinMode = Enum.LineJoinMode.Miter
            st.Enabled = false; st.Parent = f
            local function apply(s, k)
                if k == "Position" then if s.Position then f.Position = UDim2.fromOffset(s.Position.X, s.Position.Y) end
                elseif k == "Size" then if s.Size then f.Size = UDim2.fromOffset(s.Size.X, s.Size.Y) end
                elseif k == "Color" then if s.Color then f.BackgroundColor3 = s.Color; st.Color = s.Color end
                elseif k == "Thickness" then st.Thickness = math.max(s.Thickness or 1, 0.1)
                elseif k == "Transparency" or k == "Filled" then
                    local o = op(s.Transparency)
                    if s.Filled == false then f.BackgroundTransparency = 1; st.Enabled = true; st.Transparency = o
                    else f.BackgroundTransparency = o; st.Enabled = false end
                elseif k == "Visible" then f.Visible = s.Visible and true or false end
            end
            return f, apply
        elseif kind == "Line" then
            local f = Instance.new("Frame")
            f.BorderSizePixel = 0; f.AnchorPoint = Vector2.new(0.5, 0.5); f.Visible = false
            local len = nil
            local function geom(s)
                if not (s.From and s.To) then return end
                local dx, dy = s.To.X - s.From.X, s.To.Y - s.From.Y
                len = math.sqrt(dx * dx + dy * dy)
                f.Position = UDim2.fromOffset((s.From.X + s.To.X) * 0.5, (s.From.Y + s.To.Y) * 0.5)
                f.Size = UDim2.fromOffset(len, math.max(s.Thickness or 1, 0.1))
                f.Rotation = math.deg(math.atan2(dy, dx))
            end
            local function apply(s, k)
                if k == "To" or k == "From" then geom(s)
                elseif k == "Thickness" then if len then f.Size = UDim2.fromOffset(len, math.max(s.Thickness or 1, 0.1)) end
                elseif k == "Color" then if s.Color then f.BackgroundColor3 = s.Color end
                elseif k == "Transparency" then f.BackgroundTransparency = op(s.Transparency)
                elseif k == "Visible" then f.Visible = s.Visible and true or false end
            end
            return f, apply
        elseif kind == "Text" then
            local t = Instance.new("TextLabel")
            t.BackgroundTransparency = 1; t.BorderSizePixel = 0; t.Visible = false
            t.AutomaticSize = Enum.AutomaticSize.XY; t.RichText = false
            t.TextYAlignment = Enum.TextYAlignment.Top
            t.AnchorPoint = Vector2.new(0, 0); t.TextXAlignment = Enum.TextXAlignment.Left
            local st = Instance.new("UIStroke")
            st.Thickness = 1; st.Color = BLACK; st.LineJoinMode = Enum.LineJoinMode.Miter
            st.Enabled = false; st.Parent = t
            local function apply(s, k)
                if k == "Text" then t.Text = tostring(s.Text or "")
                elseif k == "Size" then t.TextSize = math.max(s.Size or 12, 1)
                elseif k == "Font" then t.Font = FONT_MAP[s.Font or 2] or Enum.Font.GothamMedium
                elseif k == "Color" then if s.Color then t.TextColor3 = s.Color end
                elseif k == "Center" or k == "RightAlign" then
                    if s.Center then t.AnchorPoint = Vector2.new(0.5, 0); t.TextXAlignment = Enum.TextXAlignment.Center
                    elseif s.RightAlign then t.AnchorPoint = Vector2.new(1, 0); t.TextXAlignment = Enum.TextXAlignment.Right
                    else t.AnchorPoint = Vector2.new(0, 0); t.TextXAlignment = Enum.TextXAlignment.Left end
                    if s.Position then t.Position = UDim2.fromOffset(s.Position.X, s.Position.Y) end
                elseif k == "Position" then if s.Position then t.Position = UDim2.fromOffset(s.Position.X, s.Position.Y) end
                elseif k == "Outline" then st.Enabled = s.Outline and true or false
                elseif k == "OutlineColor" then if s.OutlineColor then st.Color = s.OutlineColor end
                elseif k == "Transparency" then local o = op(s.Transparency); t.TextTransparency = o; st.Transparency = o
                elseif k == "Visible" then t.Visible = s.Visible and true or false end
            end
            return t, apply
        elseif kind == "Circle" then
            local f = Instance.new("Frame")
            f.BorderSizePixel = 0; f.AnchorPoint = Vector2.new(0.5, 0.5)
            f.BackgroundTransparency = 1; f.Visible = false
            local uc = Instance.new("UICorner"); uc.CornerRadius = UDim.new(1, 0); uc.Parent = f
            local st = Instance.new("UIStroke"); st.Enabled = false; st.Parent = f
            local function apply(s, k)
                if k == "Radius" then local d = 2 * (s.Radius or 0); f.Size = UDim2.fromOffset(d, d)
                elseif k == "Position" then if s.Position then f.Position = UDim2.fromOffset(s.Position.X, s.Position.Y) end
                elseif k == "Color" then if s.Color then f.BackgroundColor3 = s.Color; st.Color = s.Color end
                elseif k == "Thickness" then st.Thickness = math.max(s.Thickness or 1, 0.1)
                elseif k == "Transparency" or k == "Filled" then
                    local o = op(s.Transparency)
                    if s.Filled == false then f.BackgroundTransparency = 1; st.Enabled = true; st.Transparency = o
                    else f.BackgroundTransparency = o; st.Enabled = false end
                elseif k == "Visible" then f.Visible = s.Visible and true or false end
            end
            return f, apply
        end
    end
    screenDraw = function(kind)
        local pool = pools[kind]; if not pool then pool = {}; pools[kind] = pool end
        local inst, applyFn
        local reused = table.remove(pool)
        if reused then
            inst, applyFn = reused.inst, reused.apply
        else
            inst, applyFn = build(kind)
            if not inst then return nil end
            inst.Parent = getGui()
        end
        zc = zc + 1; inst.ZIndex = zc
        inst.Visible = false
        local state = {}
        return setmetatable({}, {
            __index = function(_, k)
                if k == "Remove" then
                    return function() inst.Visible = false; pool[#pool + 1] = { inst = inst, apply = applyFn } end
                elseif k == "TextBounds" then return inst.TextBounds end
                return state[k]
            end,
            __newindex = function(_, k, v)
                if state[k] == v then return end
                state[k] = v
                applyFn(state, k)
            end,
        })
    end
end

-- ============================================================
-- shared helpers (ported from the original)
-- ============================================================
local HEAD_PARTS  = { "HitboxHead", "HitboxHeadSmall", "Head" }
local TORSO_PARTS = { "HitboxBody", "UpperTorso", "HumanoidRootPart", "LowerTorso" }
local CLOSEST_PARTS = {
    "HitboxHead", "Head", "UpperTorso", "LowerTorso", "HumanoidRootPart",
    "LeftHand", "RightHand", "LeftFoot", "RightFoot",
}
local SANE = 100000
local function isSanePos(p)
    return p == p and math.abs(p.X) < SANE and math.abs(p.Y) < SANE and math.abs(p.Z) < SANE
end

local function envIdOf(player)
    local id = nil
    pcall(function()
        local fc = Rivals.Fighter
        if fc == nil then return end
        local f = (player == lp) and fc.LocalFighter or (fc._player_to_fighter and fc._player_to_fighter[player])
        if f == nil then return end
        id = f:Get("EnvironmentID")
        if id == nil and f.Entity ~= nil then id = f.Entity:Get("EnvironmentID") end
    end)
    return id
end
local function isTeammate(player)
    if player == lp then return true end
    local myEnv, theirEnv = envIdOf(lp), envIdOf(player)
    if myEnv ~= nil and theirEnv ~= nil and myEnv ~= theirEnv then return true end
    local a, b = lp:GetAttribute("TeamID"), player:GetAttribute("TeamID")
    if a == nil or b == nil then
        if lp.Team ~= nil and player.Team ~= nil then return lp.Team == player.Team end
        return false
    end
    return a == b
end
local function isAlive(player)
    local c = player.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    return h ~= nil and h.Health > 0
end
local function getHealth(player)
    local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if not h then return 0, 100 end
    return h.Health, h.MaxHealth
end
local function getWeaponName(player)
    local ok, res = pcall(function()
        local f = Rivals.Fighter and Rivals.Fighter._player_to_fighter and Rivals.Fighter._player_to_fighter[player]
        return f and f.EquippedItem and f.EquippedItem.Info and f.EquippedItem.Info.Name
    end)
    if ok and type(res) == "string" and res ~= "" then return res end
    return "?"
end
local function inMatch()
    local envOk = false
    pcall(function()
        local lf = Rivals.Fighter and Rivals.Fighter.LocalFighter
        if lf ~= nil and lf:Get("EnvironmentID") ~= nil and lf:IsAlive() then envOk = true end
    end)
    if envOk then return true end
    if lp:GetAttribute("TeamID") ~= nil then return true end
    if lp.Team ~= nil then return true end
    return false
end

local visParams = RaycastParams.new()
visParams.FilterType = Enum.RaycastFilterType.Exclude
local function isVisible(worldPos)
    local origin = Camera.CFrame.Position
    visParams.FilterDescendantsInstances = { lp.Character }
    local result = Workspace:Raycast(origin, worldPos - origin, visParams)
    if not result then return true end
    local hitModel = result.Instance and result.Instance:FindFirstAncestorOfClass("Model")
    if hitModel and Players:GetPlayerFromCharacter(hitModel) then return true end
    return (result.Position - worldPos).Magnitude < 3
end

local function pickPart(char, mode)
    if not char then return nil end
    if mode == "Closest" then
        local best, bestDist = nil, math.huge
        local vp = Camera.ViewportSize
        local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
        for _, name in ipairs(CLOSEST_PARTS) do
            local p = char:FindFirstChild(name)
            if p and p:IsA("BasePart") then
                local sp, on = Camera:WorldToViewportPoint(p.Position)
                if on and sp.Z > 0 then
                    local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    if d < bestDist then best, bestDist = p, d end
                end
            end
        end
        if best then return best end
    end
    local list = mode == "Torso" and TORSO_PARTS or HEAD_PARTS
    for _, name in ipairs(list) do
        local p = char:FindFirstChild(name)
        if p and p:IsA("BasePart") then return p end
    end
    return char:FindFirstChild("HumanoidRootPart")
end

-- ============================================================
-- Linoria UI
-- ============================================================
local repo = "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()
local Toggles, Options = Library.Toggles, Library.Options

local SILENT_FILE = "matchahook_lite/silent.txt"
local silentLoad = false
pcall(function()
    if isfile and isfile(SILENT_FILE) then silentLoad = readfile(SILENT_FILE) == "1" end
end)
local function saveSilent(v)
    pcall(function()
        if makefolder and isfolder and not isfolder("matchahook_lite") then makefolder("matchahook_lite") end
        writefile(SILENT_FILE, v and "1" or "0")
    end)
end

local Window = Library:CreateWindow({ Title = "matchahook lite", Center = true, AutoShow = not silentLoad })
local Tabs = {
    Combat = Window:AddTab("Combat"),
    Visuals = Window:AddTab("Visuals"),
    Move = Window:AddTab("Movement"),
    Settings = Window:AddTab("Settings"),
}

-- combat
local AimBox = Tabs.Combat:AddLeftGroupbox("Aimbot")
AimBox:AddToggle("Aimbot", { Text = "Aimbot", Default = false })
    :AddKeyPicker("AimKey", { Default = "MB2", Mode = "Hold", Text = "Aim key", NoUI = false })
AimBox:AddSlider("AimSmooth", { Text = "Smoothness (0 = instant lock)", Default = 0, Min = 0, Max = 100, Rounding = 0 })
AimBox:AddSlider("AimFOV", { Text = "FOV (degrees)", Default = 20, Min = 1, Max = 180, Rounding = 1 })
AimBox:AddDropdown("AimPart", { Values = { "Best", "Head", "Torso", "Closest" }, Default = 1, Text = "Target bone" })
AimBox:AddDropdown("AimPriority", { Values = { "Crosshair", "Health", "Distance" }, Default = 1, Text = "Target priority" })
AimBox:AddToggle("AimVis", { Text = "Visible players only", Default = false })
AimBox:AddToggle("AimTeam", { Text = "Team check", Default = true })
AimBox:AddToggle("AimPredict", { Text = "Predict movement", Default = false })
AimBox:AddToggle("AimTrack", { Text = "Tracking assist", Default = true })
AimBox:AddSlider("AimMaxDist", { Text = "Max distance", Default = 1200, Min = 100, Max = 3000, Rounding = 0 })
AimBox:AddSlider("AimDeadzone", { Text = "Deadzone (degrees)", Default = 0, Min = 0, Max = 10, Rounding = 2 })
AimBox:AddSlider("AimStick", { Text = "Target stickiness", Default = 0.15, Min = 0, Max = 0.5, Rounding = 2 })
AimBox:AddToggle("AimShowFOV", { Text = "Show FOV circle", Default = true })
AimBox:AddToggle("AimDirect", { Text = "Direct camera fallback (no mousemoverel)", Default = false })

-- visuals
local EspBox = Tabs.Visuals:AddLeftGroupbox("Player ESP")
EspBox:AddToggle("Esp", { Text = "Player ESP", Default = false })
    :AddColorPicker("EspColor", { Default = Color3.fromRGB(255, 121, 182), Title = "ESP color" })
EspBox:AddToggle("EspTeam", { Text = "Team check", Default = true })
EspBox:AddToggle("EspVisOnly", { Text = "Only visible players", Default = false })
EspBox:AddToggle("EspBoxOn", { Text = "Box", Default = true })
EspBox:AddDropdown("EspBoxStyle", { Values = { "corners", "full" }, Default = 1, Text = "Box style" })
EspBox:AddToggle("EspFill", { Text = "Shaded background", Default = true })
EspBox:AddToggle("EspName", { Text = "Name", Default = true })
EspBox:AddToggle("EspDist", { Text = "Distance", Default = true })
EspBox:AddToggle("EspWeapon", { Text = "Weapon", Default = false })
EspBox:AddToggle("EspHealth", { Text = "Health bar", Default = true })
EspBox:AddToggle("EspTracer", { Text = "Tracer", Default = true })
EspBox:AddToggle("EspHead", { Text = "Head ring", Default = true })
EspBox:AddToggle("EspSkel", { Text = "Skeleton", Default = false })
EspBox:AddSlider("EspMax", { Text = "Max distance (0 = infinite)", Default = 1200, Min = 0, Max = 3000, Rounding = 0 })
EspBox:AddSlider("EspTextSize", { Text = "Text size", Default = 13, Min = 9, Max = 22, Rounding = 0 })

-- movement
local MoveBox = Tabs.Move:AddLeftGroupbox("Fly")
MoveBox:AddToggle("Fly", { Text = "Fly", Default = false })
    :AddKeyPicker("FlyKey", { Default = "F", Mode = "Toggle", Text = "Fly key", SyncToggleState = true })
MoveBox:AddSlider("FlySpeed", { Text = "Speed", Default = 60, Min = 10, Max = 250, Rounding = 0 })
MoveBox:AddLabel("WASD move, Space up, LeftCtrl down")

-- settings
local MiscBox = Tabs.Settings:AddLeftGroupbox("Script")
MiscBox:AddToggle("Autoload", {
    Text = "Autoload after teleport", Default = genv.MH_Autoload ~= false,
    Callback = function(v) genv.MH_Autoload = v end,
})
MiscBox:AddToggle("SilentLoad", {
    Text = "Silent load (hide menu on next load)", Default = silentLoad,
    Callback = function(v) silentLoad = v; saveSilent(v) end,
})
MiscBox:AddButton({ Text = "Unload", DoubleClick = true, Func = function() Library:Unload() end })
MiscBox:AddLabel("Menu key"):AddKeyPicker("MenuKey", { Default = "RightShift", NoUI = true, Text = "Menu" })
Library.ToggleKeybind = Options.MenuKey

-- ============================================================
-- Aimbot (ported from the original: calibrated mouse deltas)
-- ============================================================
local TAU, D2R, R2D = math.pi * 2, math.pi / 180, 180 / math.pi
local MAX_TAU, RETAIN_MUL, STICKY_MEM = 0.30, 1.6, 2.0
local FF_TAU, FF_MAX, UNIT_MAX = 0.05, 12, 2000
local PITCH_LIMIT = 1.5690509975429023
local CAL_MIN, CAL_FAST_N = 1.5, 8
local BAND_LO, BAND_HI = 0.05, 6.0
local OSC_ERR, RUNAWAY_ERR = 0.02, 1.0
local SEED_MX, SEED_MY = -0.008726646259971648, -0.006719517620178168
local SEED_DX, SEED_DY = 1.0, 1.0

local _mouseMove = mousemoverel
local fovC = screenDraw("Circle")
if fovC then
    fovC.Thickness = 1; fovC.NumSides = 64; fovC.Filled = false
    fovC.Color = Color3.fromRGB(200, 200, 200); fovC.Transparency = 0.6
end

local A = {
    tgt = nil, part = nil, prevTgt = nil, lastSeenAt = 0, lastTgt = nil, lastTgtT = 0,
    gx = SEED_MX, gy = SEED_MY, sdx = SEED_MX, sdy = SEED_MY, nx = 0, ny = 0,
    sx = 0, sy = 0, fx = 0, fy = 0, lyaw = 0, lpit = 0, haveCam = false,
    ffy = 0, ffp = 0, haveTgt = false, lastPartRef = nil,
    auth = 1, flips = 0, errEma = 0, lastSign = nil, drive = 0, trips = 0, calOff = false,
    lastFOV = 0, path = "none", ctl = nil, ctlTried = false,
}

local function wrapPi(a) return (a + math.pi) % TAU - math.pi end
local function yawOf(v) return math.atan2(-v.X, -v.Z) end
local function pitchOf(v) return math.asin(math.clamp(v.Y, -1, 1)) end
local function angTo(cf, pos)
    local d = pos - cf.Position
    local m = d.Magnitude
    if m < 1e-4 then return 0 end
    return math.acos(math.clamp(cf.LookVector:Dot(d) / m, -1, 1))
end
local function fovPixels(deg)
    local vp = Camera.ViewportSize
    local lim = math.max(vp.X, vp.Y)
    if deg >= 89 then return lim end
    local half = math.tan(math.rad(Camera.FieldOfView) * 0.5)
    if half <= 0 then return lim end
    return math.clamp(math.tan(deg * D2R) / half * (vp.Y * 0.5), 4, lim)
end

local function aimValid(pl)
    if pl == lp or not isAlive(pl) then return false end
    if Toggles.AimTeam.Value and isTeammate(pl) then return false end
    local hrp = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
    if not hrp or not isSanePos(hrp.Position) then return false end
    local my = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    if my and (hrp.Position - my.Position).Magnitude > Options.AimMaxDist.Value then return false end
    return true
end
local function firstVisible(char, list, skip)
    for _, n in ipairs(list) do
        local p = char:FindFirstChild(n)
        if p and p ~= skip and p:IsA("BasePart") and isVisible(p.Position) then return p end
    end
end
local function resolveBest(char, primary)
    if not char then return primary end
    if primary and isVisible(primary.Position) then return primary end
    return firstVisible(char, HEAD_PARTS, primary) or firstVisible(char, TORSO_PARTS, primary) or primary
end

local function acquire(cf, fovR, retainR, cur)
    local mode = Options.AimPart.Value
    local pick = (mode == "Best") and "Head" or mode
    local prio = Options.AimPriority.Value
    local vis = Toggles.AimVis.Value
    local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    local bP, bPart, bAng, bScore = nil, nil, math.huge, math.huge
    local cPart, cAng, cOK = nil, math.huge, false
    for _, pl in ipairs(Players:GetPlayers()) do
        if aimValid(pl) then
            local part = pickPart(pl.Character, pick)
            if part then
                local ang = angTo(cf, part.Position)
                local isCur = (pl == cur)
                if ang <= (isCur and retainR or fovR) and ((not vis) or isVisible(part.Position)) then
                    local score = ang
                    if prio == "Health" then score = getHealth(pl) * 100 + ang
                    elseif prio == "Distance" and myRoot then
                        score = (part.Position - myRoot.Position).Magnitude * 100 + ang
                    end
                    if isCur then
                        cPart, cAng, cOK = part, ang, true
                        score = score * (1 - Options.AimStick.Value)
                    end
                    if score < bScore then bScore, bP, bPart, bAng = score, pl, part, ang end
                end
            end
        end
    end
    if prio == "Crosshair" and cOK and bP and bP ~= cur then
        if bAng > cAng - 2 * D2R then return cur, cPart, cAng end
    end
    return bP, bPart, bAng
end

local function resolvePath()
    local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
    if _mouseMove and not touchOnly then return "mouse" end
    if Toggles.AimDirect.Value or touchOnly or not _mouseMove then
        if not A.ctlTried then
            A.ctlTried = true
            task.spawn(function()
                local ps = lp:FindFirstChild("PlayerScripts")
                local m = ps and safeRequire(waitModule(ps, { "Controllers", "CameraController" }), 5)
                if type(m) == "table" and typeof(m.Rotation) == "Vector2" and type(m.ApplyRotationDelta) == "function" then
                    A.ctl = m
                    A.gx, A.gy, A.sdx, A.sdy = SEED_DX, SEED_DY, SEED_DX, SEED_DY
                    A.nx, A.ny = 0, 0
                end
            end)
        end
        if A.ctl then return "direct" end
    end
    return "none"
end

local function quant(v, frac)
    local w = v + frac
    local n = (w >= 0) and math.floor(w + 0.5) or math.ceil(w - 0.5)
    return n, w - n
end
local function emit(ux, uy)
    if A.path == "mouse" then pcall(_mouseMove, ux, uy)
    elseif A.path == "direct" and A.ctl then pcall(function() A.ctl:ApplyRotationDelta(Vector2.new(uy, ux)) end) end
end
local function calibrate(obs, sent, gain, n, seed)
    if math.abs(sent) < CAL_MIN then return gain, n end
    local s = obs / sent
    if (s * seed) <= 0 then return gain, n end
    local a = math.abs(s)
    if a < math.abs(seed) * BAND_LO or a > math.abs(seed) * BAND_HI then return gain, n end
    if n < CAL_FAST_N then return s, n + 1 end
    local r = math.abs(s / gain)
    if r < 0.34 or r > 3.0 then return gain, n end
    return gain + (s - gain) * 0.05, n + 1
end
local function clearTarget()
    A.tgt, A.part, A.prevTgt = nil, nil, nil
    A.haveTgt, A.lastPartRef = false, nil
    A.ffy, A.ffp = 0, 0
    A.flips, A.errEma, A.lastSign, A.drive = 0, 0, nil, 0
end

local function aimStep(dt)
    dt = math.clamp(dt or (1 / 60), 0.001, 0.1)
    local cf = Camera.CFrame
    local look = cf.LookVector
    local curYaw, curPit = yawOf(look), pitchOf(look)
    if A.haveCam and not A.calOff then
        A.gx, A.nx = calibrate(wrapPi(curYaw - A.lyaw), A.sx, A.gx, A.nx, A.sdx)
        A.gy, A.ny = calibrate(curPit - A.lpit, A.sy, A.gy, A.ny, A.sdy)
    end
    A.lyaw, A.lpit, A.haveCam = curYaw, curPit, true
    local fov = Camera.FieldOfView
    if math.abs(fov - A.lastFOV) > 0.5 then A.lastFOV = fov; A.nx, A.ny = 0, 0 end
    A.sx, A.sy = 0, 0

    if fovC then
        local on = Toggles.Aimbot.Value and Toggles.AimShowFOV.Value
        if on then
            local vp = Camera.ViewportSize
            fovC.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            fovC.Radius = fovPixels(Options.AimFOV.Value)
        end
        fovC.Visible = on and true or false
    end

    if not Toggles.Aimbot.Value then clearTarget(); return end
    if not inMatch() then clearTarget(); return end
    if not Options.AimKey:GetState() then clearTarget(); return end
    A.path = resolvePath()
    if A.path == "none" then clearTarget(); return end

    local fovR = math.clamp(Options.AimFOV.Value, 0.1, 180) * D2R
    local retainR = math.min(fovR * RETAIN_MUL, math.pi)
    local sticky = A.tgt
    if not sticky and A.lastTgt and (tick() - A.lastTgtT) <= STICKY_MEM then sticky = A.lastTgt end
    local tgt, part = acquire(cf, fovR, retainR, sticky)
    local now = tick()
    if tgt and part then
        A.lastSeenAt = now
    elseif A.tgt and (now - A.lastSeenAt) <= 0.2 then
        tgt, part = A.tgt, A.part
    else
        clearTarget(); return
    end
    if Options.AimPart.Value == "Best" then part = resolveBest(tgt.Character, part) or part end
    if tgt ~= A.prevTgt then
        A.haveTgt = false; A.ffy, A.ffp = 0, 0; A.prevTgt = tgt
    end
    A.tgt, A.part = tgt, part
    A.lastTgt, A.lastTgtT = tgt, now

    local targetPos = part.Position
    local tChar = tgt.Character
    local tRP = tChar and tChar:FindFirstChild("HumanoidRootPart")
    local tVel = tRP and tRP.AssemblyLinearVelocity or Vector3.zero
    local myRP = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    local myVel = myRP and myRP.AssemblyLinearVelocity or Vector3.zero
    local vRel = tVel - myVel
    if Toggles.AimPredict.Value then
        local lat = (lp:GetNetworkPing() or 0.05) + 0.03
        local v = tVel
        if v.Magnitude > 120 then v = Vector3.zero end
        local lead = v * lat
        if lead.Magnitude > 15 then lead = lead.Unit * 15 end
        targetPos = targetPos + lead
    end

    local d = targetPos - cf.Position
    local dDist = d.Magnitude
    if dDist < 1e-3 then return end
    local u = d / dDist
    local tYaw = yawOf(u)
    local tPit = math.clamp(pitchOf(u), -PITCH_LIMIT, PITCH_LIMIT)
    local errYaw = wrapPi(tYaw - curYaw)
    local errPit = tPit - curPit
    local aErr = math.sqrt(errYaw * errYaw + errPit * errPit)

    local dH2 = d.X * d.X + d.Z * d.Z
    if A.haveTgt and part == A.lastPartRef and dH2 > 1e-4 then
        local vDotU = vRel:Dot(u)
        local dH = math.sqrt(dH2)
        local rawFFY = (d.Z * vRel.X - d.X * vRel.Z) / dH2
        local rawFFP = (vRel.Y - vDotU * u.Y) / dH
        local k = math.clamp(dt / FF_TAU, 0, 1)
        A.ffy = A.ffy + (math.clamp(rawFFY, -FF_MAX, FF_MAX) - A.ffy) * k
        A.ffp = A.ffp + (math.clamp(rawFFP, -FF_MAX, FF_MAX) - A.ffp) * k
    else
        A.ffy, A.ffp = 0, 0
    end
    A.haveTgt, A.lastPartRef = true, part

    local dz = Options.AimDeadzone.Value
    if dz > 0 and aErr < dz * D2R then return end

    local smooth = math.clamp(Options.AimSmooth.Value, 0, 100)
    local hard = (smooth == 0)

    -- oscillation / runaway guards (from the original)
    A.errEma = A.errEma + (aErr - A.errEma) * math.clamp(dt / 0.15, 0, 1)
    A.drive = A.drive + dt
    local sPos = errYaw >= 0
    if A.lastSign ~= nil and sPos ~= A.lastSign then A.flips = A.flips + 1 end
    A.lastSign = sPos
    A.flips = A.flips * math.exp(-dt / 0.25)
    if A.flips >= 4 and A.errEma > OSC_ERR and not hard then
        A.auth = math.max(0.15, A.auth * 0.5); A.flips = 0
    else
        A.auth = math.min(1, A.auth + dt * 0.3)
    end
    if A.errEma > RUNAWAY_ERR and A.drive > (0.15 + (smooth / 100) * MAX_TAU * 3) and not hard then
        A.auth = math.max(0.08, A.auth * 0.5)
        A.gx, A.gy = A.sdx, A.sdy
        A.nx, A.ny = 0, 0
        A.drive = 0
        A.trips = A.trips + 1
        if A.trips >= 2 then A.calOff = true end
    end

    local alpha = 1
    if smooth > 0 then alpha = (1 - math.exp(-dt / ((smooth / 100) * MAX_TAU))) * A.auth end
    local cy, cp = errYaw * alpha, errPit * alpha
    if Toggles.AimTrack.Value and not hard then
        cy = cy + A.ffy * dt
        cp = cp + A.ffp * dt
    end
    cp = math.clamp(curPit + cp, -PITCH_LIMIT, PITCH_LIMIT) - curPit
    if A.gx == 0 or A.gy == 0 then return end
    local ux, uy = cy / A.gx, cp / A.gy
    local um = math.max(math.abs(ux), math.abs(uy))
    if um > UNIT_MAX then local k = UNIT_MAX / um; ux, uy = ux * k, uy * k end
    if A.path == "mouse" then
        ux, A.fx = quant(ux, A.fx)
        uy, A.fy = quant(uy, A.fy)
    else
        A.fx, A.fy = 0, 0
    end
    if ux == 0 and uy == 0 then return end
    emit(ux, uy)
    A.sx, A.sy = ux, uy
end

local AIM_BIND = "mh_lite_aimbot"
pcall(function() RunService:UnbindFromRenderStep(AIM_BIND) end)
RunService:BindToRenderStep(AIM_BIND, Enum.RenderPriority.Camera.Value + 1, function(dt) pcall(aimStep, dt) end)

-- ============================================================
-- Player ESP (ported from the original mesp renderer)
-- ============================================================
local espCache = {}
local BONES_R15 = {
    {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
    {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},{"LeftLowerArm","LeftHand"},
    {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},{"RightLowerArm","RightHand"},
    {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftLowerLeg"},{"LeftLowerLeg","LeftFoot"},
    {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},{"RightLowerLeg","RightFoot"},
}
local BONES_R6 = { {"Head","Torso"},{"Torso","Left Arm"},{"Torso","Right Arm"},{"Torso","Left Leg"},{"Torso","Right Leg"} }

local function slot(o, key, kind)
    local d = o[key]
    if not d then d = screenDraw(kind); o[key] = d end
    return d
end
local function list(o, key, i, kind)
    local t = o[key]
    if not t then t = {}; o[key] = t end
    if not t[i] then t[i] = screenDraw(kind) end
    return t[i]
end
local function hideObj(o)
    for _, d in pairs(o) do
        if type(d) == "table" then
            if d.Visible ~= nil then d.Visible = false
            else for _, sub in pairs(d) do if type(sub) == "table" and sub.Visible ~= nil then sub.Visible = false end end end
        end
    end
end
local function clearPlayer(p)
    local o = espCache[p]
    if not o then return end
    for _, d in pairs(o) do
        if type(d) == "table" then
            if d.Remove then pcall(d.Remove)
            else for _, sub in pairs(d) do if type(sub) == "table" and sub.Remove then pcall(sub.Remove) end end end
        end
    end
    espCache[p] = nil
end
local function line(d, x1, y1, x2, y2, thick, col, tr)
    if math.abs(x2 - x1) < 0.6 and math.abs(y2 - y1) < 0.6 then d.Visible = false; return end
    d.From = Vector2.new(x1, y1); d.To = Vector2.new(x2, y2)
    d.Thickness = thick; d.Color = col; d.Transparency = tr; d.Visible = true
end
local function rect(d, x, y, w, h, col, tr, filled, thick)
    if w < 1 or h < 1 then d.Visible = false; return end
    d.Position = Vector2.new(x, y); d.Size = Vector2.new(w, h)
    d.Color = col; d.Thickness = thick or 1; d.Transparency = tr
    d.Filled = filled and true or false; d.Visible = true
end
local function circle(d, x, y, r, col, tr, filled, thick)
    d.Position = Vector2.new(x, y); d.Radius = r; d.Color = col
    d.Thickness = thick or 1; d.Transparency = tr; d.Filled = filled and true or false; d.Visible = true
end
local function text(d, value, x, y, size, col, tr, align)
    d.Text = value; d.Size = size; d.Font = 2; d.Color = col
    d.Outline = true; d.OutlineColor = Color3.fromRGB(10, 5, 9)
    d.Center = align == "center"; d.RightAlign = false
    d.Position = Vector2.new(x, y); d.Transparency = tr; d.Visible = true
end
local function boxOf(root)
    local sp, on = Camera:WorldToViewportPoint(root.Position)
    if not on or sp.Z <= 0.6 then return nil end
    local tanHalf = math.tan(math.rad(Camera.FieldOfView) * 0.5)
    if tanHalf <= 0 then return nil end
    local px = Camera.ViewportSize.Y / (2 * sp.Z * tanHalf)
    local w, h = 4.35 * px, 6.35 * px
    if w > 3000 or h > 4000 then return nil end
    w, h = math.max(w, 9), math.max(h, 16)
    return math.floor(sp.X - w * 0.5), math.floor(sp.Y - h * 0.56), math.floor(w), math.floor(h)
end
local HP_LOW, HP_FULL = Color3.fromRGB(255, 64, 110), Color3.fromRGB(255, 150, 200)
local TEXT_COL = Color3.fromRGB(255, 238, 246)
local OCC_COL = Color3.fromRGB(146, 88, 116)

local function espStep()
    if not Toggles.Esp.Value then
        for _, o in pairs(espCache) do hideObj(o) end
        return
    end
    local now = tick()
    local vp = Camera.ViewportSize
    local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    local myPos = myRoot and myRoot.Position
    local accentBase = Options.EspColor.Value
    local ts = math.floor(Options.EspTextSize.Value)
    local maxDist = Options.EspMax.Value
    local style = Options.EspBoxStyle.Value
    local seen = {}

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and p.Character then
            local char = p.Character
            local root = char:FindFirstChild("HumanoidRootPart")
            local hum = char:FindFirstChildOfClass("Humanoid")
            if root and hum and hum.Health > 0 and isSanePos(root.Position)
                and not (Toggles.EspTeam.Value and isTeammate(p)) then
                local dist = myPos and (myPos - root.Position).Magnitude or 0
                if maxDist <= 0 or dist <= maxDist then
                    local o = espCache[p]
                    if not o then o = {}; espCache[p] = o end
                    seen[p] = true
                    local head = char:FindFirstChild("Head")
                    local vis = true
                    if head then
                        if (now - (o.visT or 0)) > 0.13 then o.vis = isVisible(head.Position); o.visT = now end
                        vis = o.vis ~= false
                    end
                    local x, y, w, h = boxOf(root)
                    if x and not (Toggles.EspVisOnly.Value and not vis) then
                        local accent = vis and accentBase or OCC_COL
                        local x2, y2, cx = x + w, y + h, x + w * 0.5
                        if Toggles.EspBoxOn.Value then
                            if Toggles.EspFill.Value then
                                rect(slot(o, "fill", "Square"), x + 1, y + 1, w - 2, h - 2, Color3.fromRGB(38, 18, 32), 0.25, true, 1)
                            elseif o.fill then o.fill.Visible = false end
                            if style == "full" then
                                if o.brackets then for _, d in ipairs(o.brackets) do d.Visible = false end end
                                rect(slot(o, "box", "Square"), x, y, w, h, accent, 1, false, 1)
                            else
                                if o.box then o.box.Visible = false end
                                local len = math.clamp(math.min(w, h) * 0.24, 7, 34)
                                local corners = { {x, y, 1, 1}, {x2, y, -1, 1}, {x, y2, 1, -1}, {x2, y2, -1, -1} }
                                for i, c in ipairs(corners) do
                                    line(list(o, "brackets", (i - 1) * 2 + 1, "Line"), c[1], c[2], c[1] + c[3] * len, c[2], 1, accent, 1)
                                    line(list(o, "brackets", (i - 1) * 2 + 2, "Line"), c[1], c[2], c[1], c[2] + c[4] * len, 1, accent, 1)
                                end
                            end
                        else
                            for _, k in ipairs({ "fill", "box" }) do if o[k] then o[k].Visible = false end end
                            if o.brackets then for _, d in ipairs(o.brackets) do d.Visible = false end end
                        end

                        if Toggles.EspHealth.Value then
                            local barX, barW = x2 + 5, 14
                            rect(slot(o, "hpbg", "Square"), barX, y, barW, h, Color3.fromRGB(24, 12, 20), 0.4, true, 1)
                            local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                            local segs, gap = 6, 1
                            local segH = math.max((h - (segs - 1) * gap) / segs, 1)
                            local filled = math.floor(frac * segs + 0.5)
                            for i = 1, segs do
                                local d = list(o, "hps", i, "Square")
                                if i > segs - filled then
                                    rect(d, barX, y + (i - 1) * (segH + gap), barW, segH, HP_LOW:Lerp(HP_FULL, i / segs), 1, true, 1)
                                else d.Visible = false end
                            end
                            text(slot(o, "hpnum", "Text"), tostring(math.floor(hum.Health + 0.5)), barX + barW * 0.5, y - 2, ts - 2, HP_LOW:Lerp(HP_FULL, frac), 1, "center")
                        else
                            if o.hpbg then o.hpbg.Visible = false end
                            if o.hpnum then o.hpnum.Visible = false end
                            if o.hps then for _, d in ipairs(o.hps) do d.Visible = false end end
                        end

                        if Toggles.EspName.Value then
                            text(slot(o, "name", "Text"), string.lower(tostring(p.DisplayName or p.Name)), cx, y - ts - 7, ts, TEXT_COL, 1, "center")
                        elseif o.name then o.name.Visible = false end
                        if Toggles.EspDist.Value then
                            text(slot(o, "dist", "Text"), string.format("%d m", math.floor(dist)), x2 + 24, y2 - ts * 2 - 2, ts - 2, accent, 1)
                        elseif o.dist then o.dist.Visible = false end
                        if Toggles.EspWeapon.Value then
                            text(slot(o, "weapon", "Text"), string.lower(tostring(getWeaponName(p))), x2 + 24, y2 - ts - 2, ts - 2, TEXT_COL, 1)
                        elseif o.weapon then o.weapon.Visible = false end

                        if Toggles.EspHead.Value and head then
                            local hs, hon = Camera:WorldToViewportPoint(head.Position)
                            if hon and hs.Z > 0 then
                                circle(slot(o, "head", "Circle"), hs.X, hs.Y, math.clamp(h * 0.055, 3, 10), accent, 1, false, 1)
                            elseif o.head then o.head.Visible = false end
                        elseif o.head then o.head.Visible = false end

                        if Toggles.EspTracer.Value then
                            line(slot(o, "tracer", "Line"), vp.X * 0.5, vp.Y, cx, y2, 1, accent, 0.6)
                        elseif o.tracer then o.tracer.Visible = false end

                        if Toggles.EspSkel.Value then
                            local isR6 = (hum.RigType == Enum.HumanoidRigType.R6) or (char:FindFirstChild("Torso") ~= nil)
                            local rig = isR6 and BONES_R6 or BONES_R15
                            for i, pair in ipairs(rig) do
                                local pa, pb = char:FindFirstChild(pair[1]), char:FindFirstChild(pair[2])
                                local d = list(o, "skel", i, "Line")
                                if pa and pb then
                                    local s1, v1 = Camera:WorldToViewportPoint(pa.Position)
                                    local s2, v2 = Camera:WorldToViewportPoint(pb.Position)
                                    if v1 and v2 and s1.Z > 0 and s2.Z > 0 then line(d, s1.X, s1.Y, s2.X, s2.Y, 1, accent, 0.7)
                                    else d.Visible = false end
                                else d.Visible = false end
                            end
                            if o.skel then for i = #rig + 1, #o.skel do o.skel[i].Visible = false end end
                        elseif o.skel then for _, d in ipairs(o.skel) do d.Visible = false end end
                    else
                        hideObj(o)
                    end
                end
            end
        end
    end
    for p, o in pairs(espCache) do
        if not seen[p] then hideObj(o) end
    end
end
track(RunService.RenderStepped:Connect(function() pcall(espStep) end))
track(Players.PlayerRemoving:Connect(clearPlayer))

-- ============================================================
-- Fly (CFrame writes at thread identity 8, same write path the
-- original used for moving the character)
-- ============================================================
local getId = getthreadidentity or get_thread_identity or getidentity
local setId = setthreadidentity or set_thread_identity or setidentity
local function setCFrame(root, cf)
    if getId and setId then
        local okPrev, prev = pcall(getId)
        if okPrev then
            pcall(setId, 8)
            local wrote = pcall(function() root.CFrame = cf end)
            pcall(setId, prev)
            if wrote then return end
        end
    end
    pcall(function() root.CFrame = cf end)
end

local wasFlying = false
local function flyCleanup()
    local ch = lp.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function() hum.PlatformStand = false end)
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    end
end
local function flyStep(dt)
    local ch = lp.Character
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not Toggles.Fly.Value or not root or not hum or hum.Health <= 0 then
        if wasFlying then wasFlying = false; flyCleanup() end
        return
    end
    wasFlying = true
    local cf = Camera.CFrame
    local dir = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += cf.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= cf.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += cf.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= cf.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
    if dir.Magnitude > 0 then dir = dir.Unit end
    pcall(function() hum.PlatformStand = true end)
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    local newPos = root.Position + dir * Options.FlySpeed.Value * math.clamp(dt or 1 / 60, 0, 0.1)
    local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
    if flatLook.Magnitude > 0.01 then
        setCFrame(root, CFrame.lookAt(newPos, newPos + flatLook))
    else
        setCFrame(root, CFrame.new(newPos) * root.CFrame.Rotation)
    end
end
track(RunService.Heartbeat:Connect(function(dt) pcall(flyStep, dt) end))
track(RunService.Stepped:Connect(function(_, dt) pcall(flyStep, dt) end))

-- ============================================================
-- autoload (getgenv + teleport queue)
-- ============================================================
local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
track(lp.OnTeleport:Connect(function()
    if genv.MH_Autoload == false or not queue then return end
    pcall(queue, ('getgenv().MH_Autoload=true;loadstring(game:HttpGet("%s"))()'):format(SCRIPT_URL))
end))

-- ============================================================
-- unload
-- ============================================================
local function unload()
    pcall(function() RunService:UnbindFromRenderStep(AIM_BIND) end)
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for p in pairs(espCache) do clearPlayer(p) end
    if fovC then pcall(fovC.Remove) end
    pcall(flyCleanup)
    genv.MH_Unload = nil
end
genv.MH_Unload = unload
Library:OnUnload(unload)

-- ============================================================
-- config / theme
-- ============================================================
ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKey" })
ThemeManager:SetFolder("matchahook_lite")
SaveManager:SetFolder("matchahook_lite")
SaveManager:BuildConfigSection(Tabs.Settings)
ThemeManager:ApplyToTab(Tabs.Settings)
SaveManager:LoadAutoloadConfig()

if not silentLoad then
    Library:Notify("matchahook lite loaded - RightShift opens the menu", 4)
end
