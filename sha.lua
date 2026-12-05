-- matchahook lite: aimbot + player esp + fly (Linoria UI)
local SCRIPT_URL = "https://raw.githubusercontent.com/indirectflower/sidequests/refs/heads/main/sha.lua"

-- ---------- single-instance guard (getgenv) ----------
local genv = (getgenv and getgenv()) or _G
if genv.MH_Unload then pcall(genv.MH_Unload) end
if genv.MH_Autoload == nil then genv.MH_Autoload = true end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local lp = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function() Camera = Workspace.CurrentCamera end)

-- ---------- Linoria ----------
local repo = "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()
local Toggles, Options = Library.Toggles, Library.Options

local Window = Library:CreateWindow({ Title = "matchahook lite", Center = true, AutoShow = true })
local Tabs = {
    Combat = Window:AddTab("Combat"),
    Visuals = Window:AddTab("Visuals"),
    Move = Window:AddTab("Movement"),
    Settings = Window:AddTab("Settings"),
}

-- ---------- helpers ----------
local function isTeammate(p)
    local a, b = lp:GetAttribute("TeamID"), p:GetAttribute("TeamID")
    if a ~= nil and b ~= nil then return a == b end
    if lp.Team and p.Team then return lp.Team == p.Team end
    return false
end

local function getChar(p)
    local c = p.Character
    if not c then return end
    local hum = c:FindFirstChildOfClass("Humanoid")
    local root = c:FindFirstChild("HumanoidRootPart")
    if not hum or hum.Health <= 0 or not root then return end
    return c, hum, root
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function visible(part, char)
    rayParams.FilterDescendantsInstances = { lp.Character }
    local origin = Camera.CFrame.Position
    local hit = Workspace:Raycast(origin, part.Position - origin, rayParams)
    return hit == nil or hit.Instance:IsDescendantOf(char)
end

local function aimPartOf(char)
    local choice = Options.AimPart and Options.AimPart.Value or "Head"
    if choice == "Torso" then
        return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
    end
    return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end

-- ---------- UI: combat ----------
local AimBox = Tabs.Combat:AddLeftGroupbox("Aimbot")
AimBox:AddToggle("Aimbot", { Text = "Aimbot", Default = false })
    :AddKeyPicker("AimKey", { Default = "MB2", Mode = "Hold", Text = "Aim key", NoUI = false })
AimBox:AddToggle("TeamCheck", { Text = "Team check", Default = true })
AimBox:AddToggle("VisCheck", { Text = "Visible only", Default = true })
AimBox:AddToggle("ShowFOV", { Text = "Show FOV circle", Default = true })
AimBox:AddSlider("FOV", { Text = "FOV (pixels)", Default = 150, Min = 10, Max = 800, Rounding = 0 })
AimBox:AddSlider("Smooth", { Text = "Smoothing (1 = instant)", Default = 5, Min = 1, Max = 30, Rounding = 0 })
AimBox:AddSlider("MaxDist", { Text = "Max distance", Default = 1000, Min = 50, Max = 3000, Rounding = 0 })
AimBox:AddDropdown("AimPart", { Values = { "Head", "Torso" }, Default = 1, Text = "Target part" })

-- ---------- UI: visuals ----------
local EspBox = Tabs.Visuals:AddLeftGroupbox("Player ESP")
EspBox:AddToggle("Esp", { Text = "Enable ESP", Default = false })
    :AddColorPicker("EspColor", { Default = Color3.fromRGB(255, 99, 170), Title = "ESP color" })
EspBox:AddToggle("EspTeam", { Text = "Team check", Default = true })
EspBox:AddToggle("EspBox", { Text = "Box", Default = true })
EspBox:AddToggle("EspName", { Text = "Name", Default = true })
EspBox:AddToggle("EspHealth", { Text = "Health bar", Default = true })
EspBox:AddToggle("EspDist", { Text = "Distance", Default = true })
EspBox:AddToggle("EspTracer", { Text = "Tracer", Default = false })
EspBox:AddSlider("EspMax", { Text = "Max distance", Default = 1500, Min = 50, Max = 5000, Rounding = 0 })

-- ---------- UI: movement ----------
local MoveBox = Tabs.Move:AddLeftGroupbox("Fly")
MoveBox:AddToggle("Fly", { Text = "Fly", Default = false })
    :AddKeyPicker("FlyKey", { Default = "F", Mode = "Toggle", Text = "Fly key", SyncToggleState = true })
MoveBox:AddSlider("FlySpeed", { Text = "Speed", Default = 60, Min = 10, Max = 250, Rounding = 0 })
MoveBox:AddLabel("WASD move, Space up, LeftCtrl down")

-- ---------- UI: settings ----------
local MiscBox = Tabs.Settings:AddLeftGroupbox("Script")
MiscBox:AddToggle("Autoload", {
    Text = "Autoload after teleport",
    Default = genv.MH_Autoload ~= false,
    Callback = function(v) genv.MH_Autoload = v end,
})
MiscBox:AddButton({ Text = "Unload", DoubleClick = true, Func = function() Library:Unload() end })
MiscBox:AddLabel("Menu key"):AddKeyPicker("MenuKey", { Default = "RightShift", NoUI = true, Text = "Menu" })
Library.ToggleKeybind = Options.MenuKey

-- ---------- FOV circle ----------
local hasDrawing = typeof(Drawing) == "table" or typeof(Drawing) == "userdata"
local fovCircle
if hasDrawing then
    fovCircle = Drawing.new("Circle")
    fovCircle.Thickness = 1
    fovCircle.NumSides = 64
    fovCircle.Filled = false
    fovCircle.Color = Color3.fromRGB(255, 255, 255)
    fovCircle.Transparency = 0.6
    fovCircle.Visible = false
end

-- ---------- aimbot ----------
local function getTarget()
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X / 2, vp.Y / 2)
    local best, bestPart, bestD = nil, nil, Options.FOV.Value
    local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and not (Toggles.TeamCheck.Value and isTeammate(p)) then
            local char, _, root = getChar(p)
            if char then
                local part = aimPartOf(char)
                if part and (not myRoot or (root.Position - myRoot.Position).Magnitude <= Options.MaxDist.Value) then
                    local sp, on = Camera:WorldToViewportPoint(part.Position)
                    if on then
                        local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                        if d < bestD and (not Toggles.VisCheck.Value or visible(part, char)) then
                            best, bestPart, bestD = p, part, d
                        end
                    end
                end
            end
        end
    end
    return best, bestPart
end

local function aimStep()
    if fovCircle then
        local vp = Camera.ViewportSize
        fovCircle.Position = Vector2.new(vp.X / 2, vp.Y / 2)
        fovCircle.Radius = Options.FOV.Value
        fovCircle.Visible = Toggles.Aimbot.Value and Toggles.ShowFOV.Value
    end
    if not Toggles.Aimbot.Value or not Options.AimKey:GetState() then return end
    local _, part = getTarget()
    if not part then return end
    local smooth = math.max(Options.Smooth.Value, 1)
    local sp = Camera:WorldToViewportPoint(part.Position)
    if mousemoverel then
        local vp = Camera.ViewportSize
        local dx = (sp.X - vp.X / 2) / smooth
        local dy = (sp.Y - vp.Y / 2) / smooth
        mousemoverel(dx, dy)
    else
        local goal = CFrame.lookAt(Camera.CFrame.Position, part.Position)
        Camera.CFrame = Camera.CFrame:Lerp(goal, 1 / smooth)
    end
end

-- ---------- ESP ----------
local espObjs = {}

local function newDraw(kind, props)
    local d = Drawing.new(kind)
    for k, v in pairs(props) do d[k] = v end
    d.Visible = false
    return d
end

local function getEsp(p)
    local o = espObjs[p]
    if o then return o end
    o = {
        box = newDraw("Square", { Thickness = 1, Filled = false }),
        outline = newDraw("Square", { Thickness = 3, Filled = false, Color = Color3.new(0, 0, 0) }),
        name = newDraw("Text", { Size = 13, Center = true, Outline = true }),
        dist = newDraw("Text", { Size = 12, Center = true, Outline = true }),
        hpBg = newDraw("Line", { Thickness = 4, Color = Color3.new(0, 0, 0) }),
        hp = newDraw("Line", { Thickness = 2 }),
        tracer = newDraw("Line", { Thickness = 1 }),
    }
    espObjs[p] = o
    return o
end

local function hideEsp(o)
    for _, d in pairs(o) do d.Visible = false end
end

local function removeEsp(p)
    local o = espObjs[p]
    if not o then return end
    for _, d in pairs(o) do pcall(function() d:Remove() end) end
    espObjs[p] = nil
end

local function espStep()
    if not hasDrawing then return end
    if not Toggles.Esp.Value then
        for _, o in pairs(espObjs) do hideEsp(o) end
        return
    end
    local color = Options.EspColor.Value
    local vp = Camera.ViewportSize
    local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local o = getEsp(p)
            local char, hum, root = getChar(p)
            local shown = false
            if char and not (Toggles.EspTeam.Value and isTeammate(p)) then
                local dist = myRoot and (myRoot.Position - root.Position).Magnitude or 0
                if dist <= Options.EspMax.Value then
                    local head = char:FindFirstChild("Head") or root
                    local top, onT = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.8, 0))
                    local bot, onB = Camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3, 0))
                    if onT and onB and top.Z > 0 and bot.Z > 0 then
                        shown = true
                        local h = math.abs(bot.Y - top.Y)
                        local w = h / 2
                        local x, y = bot.X - w / 2, top.Y
                        local boxOn = Toggles.EspBox.Value
                        o.outline.Visible = boxOn
                        o.box.Visible = boxOn
                        if boxOn then
                            o.outline.Position = Vector2.new(x, y)
                            o.outline.Size = Vector2.new(w, h)
                            o.box.Position = Vector2.new(x, y)
                            o.box.Size = Vector2.new(w, h)
                            o.box.Color = color
                        end
                        o.name.Visible = Toggles.EspName.Value
                        if o.name.Visible then
                            o.name.Text = p.DisplayName
                            o.name.Position = Vector2.new(bot.X, y - 15)
                            o.name.Color = Color3.new(1, 1, 1)
                        end
                        o.dist.Visible = Toggles.EspDist.Value
                        if o.dist.Visible then
                            o.dist.Text = math.floor(dist) .. "m"
                            o.dist.Position = Vector2.new(bot.X, y + h + 2)
                            o.dist.Color = color
                        end
                        local hpOn = Toggles.EspHealth.Value
                        o.hpBg.Visible, o.hp.Visible = hpOn, hpOn
                        if hpOn then
                            local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                            local bx = x - 5
                            o.hpBg.From = Vector2.new(bx, y + h + 1)
                            o.hpBg.To = Vector2.new(bx, y - 1)
                            o.hp.From = Vector2.new(bx, y + h)
                            o.hp.To = Vector2.new(bx, y + h - h * frac)
                            o.hp.Color = Color3.fromRGB(255, 64, 64):Lerp(Color3.fromRGB(80, 255, 120), frac)
                        end
                        o.tracer.Visible = Toggles.EspTracer.Value
                        if o.tracer.Visible then
                            o.tracer.From = Vector2.new(vp.X / 2, vp.Y)
                            o.tracer.To = Vector2.new(bot.X, bot.Y)
                            o.tracer.Color = color
                        end
                    end
                end
            end
            if not shown then hideEsp(o) end
        end
    end
end

-- ---------- fly ----------
local function flyStep()
    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum then return end
    if not Toggles.Fly.Value then
        if hum.PlatformStand then hum.PlatformStand = false end
        return
    end
    hum.PlatformStand = true
    local cf = Camera.CFrame
    local dir = Vector3.zero
    if UIS:IsKeyDown(Enum.KeyCode.W) then dir += cf.LookVector end
    if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= cf.LookVector end
    if UIS:IsKeyDown(Enum.KeyCode.D) then dir += cf.RightVector end
    if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= cf.RightVector end
    if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
    if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
    if dir.Magnitude > 0 then dir = dir.Unit end
    root.AssemblyLinearVelocity = dir * Options.FlySpeed.Value
    root.AssemblyAngularVelocity = Vector3.zero
end

-- ---------- connections ----------
local conns = {}
conns[#conns + 1] = RunService.RenderStepped:Connect(function()
    pcall(aimStep)
    pcall(espStep)
end)
conns[#conns + 1] = RunService.Heartbeat:Connect(function() pcall(flyStep) end)
conns[#conns + 1] = Players.PlayerRemoving:Connect(removeEsp)

-- ---------- autoload (getgenv + teleport queue) ----------
local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
conns[#conns + 1] = lp.OnTeleport:Connect(function()
    if genv.MH_Autoload == false or not queue then return end
    pcall(queue, ('getgenv().MH_Autoload=true;loadstring(game:HttpGet("%s"))()'):format(SCRIPT_URL))
end)

-- ---------- unload ----------
local function unload()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for p in pairs(espObjs) do removeEsp(p) end
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.PlatformStand = false end
    genv.MH_Unload = nil
end
genv.MH_Unload = unload
Library:OnUnload(unload)

-- ---------- config / theme ----------
ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKey" })
ThemeManager:SetFolder("matchahook_lite")
SaveManager:SetFolder("matchahook_lite")
SaveManager:BuildConfigSection(Tabs.Settings)
ThemeManager:ApplyToTab(Tabs.Settings)
SaveManager:LoadAutoloadConfig()

Library:Notify("matchahook lite loaded", 4)
