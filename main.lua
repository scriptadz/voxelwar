local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local env = (getgenv and getgenv()) or _G
if type(env._VoxelWarsHubCleanup) == "function" then
    pcall(env._VoxelWarsHubCleanup)
end

local LocalPlayer = Players.LocalPlayer
local BotRigsFolder = Workspace:FindFirstChild("BotRigs")
local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local alive = true
local connections = {}
local function trackConn(conn)
    if conn then table.insert(connections, conn) end
    return conn
end

-- === SETTINGS ===
local Settings = {
    -- ESP
    ESPEnabled = true,
    ESPBox = true,
    ESPHealth = true,
    ESPWeapon = true,
    ESPDistance = true,
    ESPTracer = false,
    IncludeBots = true,
    ShowTeammates = false,

    -- Aimbot
    AimbotEnabled = true,
    AimMode = "Camera", -- "Camera" (Mobile+PC) | "Mouse" (PC only)
    AimTrigger = isMobile and "Touch Btn" or "Auto (FOV)", -- "Touch Btn" | "Auto (FOV)" | "While Firing" | "RMB (PC)"
    AimPart = "Head",   -- "Head" | "UpperTorso" | "HumanoidRootPart"
    AimSmooth = 4,      -- 1 = instant snap, higher = smoother
    FOVRadius = 130,
    ShowFOV = true,
    WallCheck = true,

    -- General
    TeamCheck = true,
    ToggleUIKey = Enum.KeyCode.RightShift,
}

-- === TARGET CACHE (Players + Bots) ===
local targets = {}

local function createESPObjects()
    local box = Drawing.new("Square")
    box.Thickness = 1.5
    box.Filled = false
    box.Visible = false
    box.ZIndex = 2

    local boxOutline = Drawing.new("Square")
    boxOutline.Thickness = 3
    boxOutline.Filled = false
    boxOutline.Color = Color3.fromRGB(0, 0, 0)
    boxOutline.Visible = false
    boxOutline.ZIndex = 1

    local tracer = Drawing.new("Line")
    tracer.Thickness = 1.2
    tracer.Visible = false
    tracer.ZIndex = 1

    local hpBg = Drawing.new("Line")
    hpBg.Thickness = 3.5
    hpBg.Color = Color3.fromRGB(15, 15, 15)
    hpBg.Visible = false
    hpBg.ZIndex = 1

    local hpBar = Drawing.new("Line")
    hpBar.Thickness = 2
    hpBar.Visible = false
    hpBar.ZIndex = 2

    local label = Drawing.new("Text")
    label.Size = 13
    label.Center = true
    label.Outline = true
    label.Font = Drawing.Fonts and Drawing.Fonts.Plex or 2
    label.Visible = false
    label.ZIndex = 3

    return {
        Box = box,
        BoxOutline = boxOutline,
        Tracer = tracer,
        HpBg = hpBg,
        HpBar = hpBar,
        Label = label,
    }
end

local function hideESP(esp)
    if not esp then return end
    esp.Box.Visible = false
    esp.BoxOutline.Visible = false
    esp.Tracer.Visible = false
    esp.HpBg.Visible = false
    esp.HpBar.Visible = false
    esp.Label.Visible = false
end

local function destroyESP(esp)
    if not esp then return end
    for _, obj in pairs(esp) do
        pcall(function() obj:Remove() end)
    end
end

local function getTargetPart(entry, partName)
    if partName == "UpperTorso" then
        return entry.torso or entry.root or entry.head
    elseif partName == "HumanoidRootPart" then
        return entry.root or entry.torso or entry.head
    end
    return entry.head or entry.torso or entry.root
end

local function removeTarget(model)
    local entry = targets[model]
    if not entry then return end
    destroyESP(entry.esp)
    targets[model] = nil
end

local function registerModel(model, playerObj, isBot)
    if not alive or not model or not model:IsA("Model") then return end
    if playerObj == LocalPlayer or model == LocalPlayer.Character then return end
    if targets[model] then return end

    task.spawn(function()
        local hum = model:FindFirstChildOfClass("Humanoid") or model:WaitForChild("Humanoid", 5)
        local head = model:FindFirstChild("Head") or model:WaitForChild("Head", 5)
        local hrp = model:FindFirstChild("HumanoidRootPart") or model:WaitForChild("HumanoidRootPart", 5)
        if not alive or not model.Parent or not hum or not head then return end

        local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso") or hrp

        targets[model] = {
            model = model,
            player = playerObj,
            isBot = isBot,
            name = playerObj and playerObj.Name or model.Name,
            hum = hum,
            head = head,
            torso = torso or head,
            root = hrp or torso or head,
            esp = createESPObjects(),
        }
    end)
end

-- Hook Players
local function hookPlayer(plr)
    if plr == LocalPlayer then return end
    if plr.Character then
        registerModel(plr.Character, plr, false)
    end
    trackConn(plr.CharacterAdded:Connect(function(char)
        registerModel(char, plr, false)
    end))
    trackConn(plr.CharacterRemoving:Connect(function(char)
        removeTarget(char)
    end))
end

for _, plr in ipairs(Players:GetPlayers()) do
    hookPlayer(plr)
end
trackConn(Players.PlayerAdded:Connect(hookPlayer))
trackConn(Players.PlayerRemoving:Connect(function(plr)
    if plr.Character then
        removeTarget(plr.Character)
    end
end))

-- Hook BotRigs
local function hookBotFolder(folder)
    if not folder then return end
    for _, bot in ipairs(folder:GetChildren()) do
        registerModel(bot, nil, true)
    end
    trackConn(folder.ChildAdded:Connect(function(bot)
        registerModel(bot, nil, true)
    end))
    trackConn(folder.ChildRemoved:Connect(function(bot)
        removeTarget(bot)
    end))
end

if BotRigsFolder then
    hookBotFolder(BotRigsFolder)
else
    trackConn(Workspace.ChildAdded:Connect(function(child)
        if child.Name == "BotRigs" and not BotRigsFolder then
            BotRigsFolder = child
            hookBotFolder(child)
        end
    end))
end

local function isEnemyTarget(entry)
    if not Settings.TeamCheck then return true end
    local myTeam = LocalPlayer.Team and LocalPlayer.Team.Name
    if not myTeam then return true end

    local theirTeam
    if entry.player then
        theirTeam = entry.player.Team and entry.player.Team.Name
    elseif entry.isBot then
        theirTeam = entry.model:GetAttribute("Team")
    end
    if not theirTeam then return true end
    return myTeam ~= theirTeam
end

local function getWeaponName(model)
    local tool = model:FindFirstChildOfClass("Tool")
    return tool and tool.Name or ""
end

-- === FOV CIRCLE ===
local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1.4
FOVCircle.NumSides = 64
FOVCircle.Filled = false
FOVCircle.Color = Color3.fromRGB(255, 255, 255)
FOVCircle.Transparency = 0.75
FOVCircle.Radius = Settings.FOVRadius
FOVCircle.Visible = false

-- === WALL CHECK ===
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function isPartVisible(cam, targetPart, targetModel)
    if not Settings.WallCheck then return true end
    local origin = cam.CFrame.Position
    local dir = targetPart.Position - origin

    local ignoreList = {cam}
    if LocalPlayer.Character then
        table.insert(ignoreList, LocalPlayer.Character)
    end
    for _, fName in ipairs({"VoxelChips", "VoxelLoose", "SpawnShields", "SniperRounds", "DamageSmokeFX", "GroundFireFX", "VoxelSmoke"}) do
        local f = Workspace:FindFirstChild(fName)
        if f then table.insert(ignoreList, f) end
    end

    rayParams.FilterDescendantsInstances = ignoreList
    local res = Workspace:Raycast(origin, dir, rayParams)
    if not res then return true end
    return res.Instance:IsDescendantOf(targetModel)
end

-- === TOUCH + MOUSE DRAG HELPER ===
local function makeDraggable(handle, target)
    local dragging = false
    local dragInput = nil
    local dragStart = nil
    local startPos = nil

    trackConn(handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragInput = input
            dragStart = input.Position
            startPos = target.Position
        end
    end))
    trackConn(UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        if input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement then
            local delta = input.Position - dragStart
            target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))
    trackConn(UserInputService.InputEnded:Connect(function(input)
        if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            dragInput = nil
        end
    end))
end

-- === GUI MENU (MOBILE & PC) ===
local guiParent = (gethui and gethui()) or CoreGui
if guiParent:FindFirstChild("VoxelWarsHub") then
    guiParent.VoxelWarsHub:Destroy()
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "VoxelWarsHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = guiParent

-- Floating Pill to Reopen Menu on Mobile
local OpenPill = Instance.new("TextButton")
OpenPill.Size = UDim2.new(0, 56, 0, 30)
OpenPill.Position = UDim2.new(0.02, 0, 0.14, 0)
OpenPill.BackgroundColor3 = Color3.fromRGB(32, 34, 44)
OpenPill.Text = "VW"
OpenPill.TextColor3 = Color3.fromRGB(255, 255, 255)
OpenPill.Font = Enum.Font.GothamBold
OpenPill.TextSize = 13
OpenPill.Visible = false
OpenPill.Parent = ScreenGui
Instance.new("UICorner", OpenPill).CornerRadius = UDim.new(0, 8)
local pillStroke = Instance.new("UIStroke", OpenPill)
pillStroke.Color = Color3.fromRGB(70, 140, 220)
pillStroke.Thickness = 1.5
makeDraggable(OpenPill, OpenPill)

-- Floating Mobile Touch Aim Button
local touchAimHeld = false
local TouchAimBtn = Instance.new("TextButton")
TouchAimBtn.Size = UDim2.new(0, 68, 0, 68)
TouchAimBtn.Position = UDim2.new(0.84, 0, 0.45, 0)
TouchAimBtn.BackgroundColor3 = Color3.fromRGB(36, 38, 50)
TouchAimBtn.BackgroundTransparency = 0.25
TouchAimBtn.Text = "AIM"
TouchAimBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TouchAimBtn.Font = Enum.Font.GothamBold
TouchAimBtn.TextSize = 14
TouchAimBtn.Visible = (Settings.AimbotEnabled and Settings.AimTrigger == "Touch Btn")
TouchAimBtn.Parent = ScreenGui
Instance.new("UICorner", TouchAimBtn).CornerRadius = UDim.new(1, 0)
local aimBtnStroke = Instance.new("UIStroke", TouchAimBtn)
aimBtnStroke.Color = Color3.fromRGB(220, 75, 75)
aimBtnStroke.Thickness = 2

trackConn(TouchAimBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        touchAimHeld = true
        TouchAimBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 55)
    end
end))
trackConn(TouchAimBtn.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        touchAimHeld = false
        TouchAimBtn.BackgroundColor3 = Color3.fromRGB(36, 38, 50)
    end
end))

local EXPANDED_H = 315
local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 232, 0, EXPANDED_H)
MainFrame.Position = UDim2.new(0.02, 0, 0.14, 0)
MainFrame.BackgroundColor3 = Color3.fromRGB(22, 23, 30)
MainFrame.BorderSizePixel = 0
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 8)

local stroke = Instance.new("UIStroke", MainFrame)
stroke.Color = Color3.fromRGB(65, 70, 88)
stroke.Thickness = 1.5

local TopBar = Instance.new("Frame")
TopBar.Size = UDim2.new(1, 0, 0, 32)
TopBar.BackgroundColor3 = Color3.fromRGB(32, 34, 44)
TopBar.BorderSizePixel = 0
TopBar.Parent = MainFrame
Instance.new("UICorner", TopBar).CornerRadius = UDim.new(0, 8)
makeDraggable(TopBar, MainFrame)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -88, 1, 0)
Title.Position = UDim2.new(0, 10, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "Voxel Wars | Mobile"
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 12
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = TopBar

local HideBtn = Instance.new("TextButton")
HideBtn.Size = UDim2.new(0, 24, 0, 24)
HideBtn.Position = UDim2.new(1, -80, 0, 4)
HideBtn.BackgroundColor3 = Color3.fromRGB(50, 52, 66)
HideBtn.Text = "H"
HideBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
HideBtn.Font = Enum.Font.GothamBold
HideBtn.TextSize = 12
HideBtn.Parent = TopBar
Instance.new("UICorner", HideBtn).CornerRadius = UDim.new(0, 6)

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 24, 0, 24)
MinBtn.Position = UDim2.new(1, -54, 0, 4)
MinBtn.BackgroundColor3 = Color3.fromRGB(50, 52, 66)
MinBtn.Text = "-"
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.Font = Enum.Font.GothamBold
MinBtn.TextSize = 15
MinBtn.Parent = TopBar
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 24, 0, 24)
CloseBtn.Position = UDim2.new(1, -28, 0, 4)
CloseBtn.BackgroundColor3 = Color3.fromRGB(150, 48, 56)
CloseBtn.Text = "X"
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 12
CloseBtn.Parent = TopBar
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)

local Container = Instance.new("ScrollingFrame")
Container.Size = UDim2.new(1, -12, 1, -38)
Container.Position = UDim2.new(0, 6, 0, 35)
Container.BackgroundTransparency = 1
Container.BorderSizePixel = 0
Container.ScrollBarThickness = 3
Container.CanvasSize = UDim2.new(0, 0, 0, 0)
Container.AutomaticCanvasSize = Enum.AutomaticSize.Y
Container.Parent = MainFrame

local UIList = Instance.new("UIListLayout", Container)
UIList.Padding = UDim.new(0, 5)

local UIPad = Instance.new("UIPadding", Container)
UIPad.PaddingRight = UDim.new(0, 5)
UIPad.PaddingBottom = UDim.new(0, 6)

local minimized = false
trackConn(MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    Container.Visible = not minimized
    MainFrame.Size = minimized and UDim2.new(0, 232, 0, 32) or UDim2.new(0, 232, 0, EXPANDED_H)
    MinBtn.Text = minimized and "+" or "-"
end))

local function toggleMenuHidden()
    local showMain = not MainFrame.Visible
    MainFrame.Visible = showMain
    OpenPill.Visible = not showMain
end

trackConn(HideBtn.MouseButton1Click:Connect(toggleMenuHidden))
trackConn(OpenPill.MouseButton1Click:Connect(toggleMenuHidden))

local function cleanupAll()
    if not alive then return end
    alive = false
    touchAimHeld = false
    for _, conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(connections)
    for model, _ in pairs(targets) do
        removeTarget(model)
    end
    pcall(function() FOVCircle:Remove() end)
    if ScreenGui and ScreenGui.Parent then
        ScreenGui:Destroy()
    end
    if env._VoxelWarsHubCleanup == cleanupAll then
        env._VoxelWarsHubCleanup = nil
    end
end
env._VoxelWarsHubCleanup = cleanupAll

trackConn(CloseBtn.MouseButton1Click:Connect(cleanupAll))
trackConn(UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Settings.ToggleUIKey and MainFrame and MainFrame.Parent then
        toggleMenuHidden()
    end
end))

local function refreshTouchAimVisibility()
    if TouchAimBtn and TouchAimBtn.Parent then
        TouchAimBtn.Visible = Settings.AimbotEnabled and (Settings.AimTrigger == "Touch Btn")
        if not TouchAimBtn.Visible then
            touchAimHeld = false
            TouchAimBtn.BackgroundColor3 = Color3.fromRGB(36, 38, 50)
        end
    end
end

local function addToggle(text, default, cb)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 30)
    btn.BackgroundColor3 = default and Color3.fromRGB(44, 136, 84) or Color3.fromRGB(44, 46, 58)
    btn.Text = text .. ": " .. (default and "ON" or "OFF")
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 12
    btn.Parent = Container
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

    local st = default
    trackConn(btn.MouseButton1Click:Connect(function()
        st = not st
        btn.BackgroundColor3 = st and Color3.fromRGB(44, 136, 84) or Color3.fromRGB(44, 46, 58)
        btn.Text = text .. ": " .. (st and "ON" or "OFF")
        cb(st)
    end))
end

local function addCycler(label, options, startIdx, fmt, cb)
    local idx = startIdx
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 28)
    btn.BackgroundColor3 = Color3.fromRGB(36, 38, 48)
    btn.Text = label .. ": " .. fmt(options[idx])
    btn.TextColor3 = Color3.fromRGB(210, 215, 230)
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 11
    btn.Parent = Container
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

    trackConn(btn.MouseButton1Click:Connect(function()
        idx = (idx % #options) + 1
        btn.Text = label .. ": " .. fmt(options[idx])
        cb(options[idx])
    end))
end

addToggle("ESP (Box/HP/Weapon)", Settings.ESPEnabled, function(v) Settings.ESPEnabled = v end)
addToggle("ESP Tracers", Settings.ESPTracer, function(v) Settings.ESPTracer = v end)
addToggle("Include Bots", Settings.IncludeBots, function(v) Settings.IncludeBots = v end)
addToggle("Show Teammates", Settings.ShowTeammates, function(v) Settings.ShowTeammates = v end)
addToggle("Team Check", Settings.TeamCheck, function(v) Settings.TeamCheck = v end)
addToggle("Aimbot", Settings.AimbotEnabled, function(v)
    Settings.AimbotEnabled = v
    refreshTouchAimVisibility()
end)

local triggerOptions = {"Touch Btn", "Auto (FOV)", "While Firing", "RMB (PC)"}
local triggerStartIdx = table.find(triggerOptions, Settings.AimTrigger) or 1
addCycler("Aim Trigger", triggerOptions, triggerStartIdx, function(v) return v end, function(v)
    Settings.AimTrigger = v
    refreshTouchAimVisibility()
end)

addCycler("Aim Mode", {"Camera", "Mouse"}, 1, function(v) return v end, function(v) Settings.AimMode = v end)
addCycler("Aim Target", {"Head", "UpperTorso", "HumanoidRootPart"}, 1, function(v) return v end, function(v) Settings.AimPart = v end)
addCycler("Aim Smoothing", {1, 2, 4, 6, 9}, 3, function(v) return tostring(v) end, function(v) Settings.AimSmooth = v end)
addCycler("FOV Size", {80, 110, 130, 180, 250}, 3, function(v) return tostring(v) end, function(v) Settings.FOVRadius = v end)
addToggle("Wall Check", Settings.WallCheck, function(v) Settings.WallCheck = v end)

local function isAimActive()
    if UserInputService:GetFocusedTextBox() then return false end
    if Settings.AimTrigger == "Auto (FOV)" then
        return true
    elseif Settings.AimTrigger == "Touch Btn" then
        return touchAimHeld
    elseif Settings.AimTrigger == "While Firing" then
        return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
    elseif Settings.AimTrigger == "RMB (PC)" then
        return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    end
    return false
end

-- === MAIN LOOP (ESP + AIMBOT) ===
trackConn(RunService.RenderStepped:Connect(function()
    if not alive then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end

    local vp = cam.ViewportSize
    local screenCenter = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local mouseLoc = UserInputService:GetMouseLocation()
    local aimOrigin2D = (isMobile or Settings.AimMode == "Camera" or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter)
        and screenCenter or mouseLoc

    FOVCircle.Position = aimOrigin2D
    FOVCircle.Radius = Settings.FOVRadius
    FOVCircle.Visible = Settings.AimbotEnabled and Settings.ShowFOV

    local bestAimPart = nil
    local bestAimScreen = nil
    local bestAimDist2D = Settings.FOVRadius

    for model, entry in pairs(targets) do
        if not model.Parent then
            removeTarget(model)
        else
            local botDisabled = entry.isBot and not Settings.IncludeBots
            local pickingTeam = entry.player and entry.player:GetAttribute("PickingTeam") == true
            local isAliveTarget = entry.hum and entry.hum.Health > 0 and (not entry.isBot or entry.model:GetAttribute("Alive") ~= false)

            if botDisabled or pickingTeam or not entry.head or not entry.head.Parent then
                hideESP(entry.esp)
            else
                local isEnemy = isEnemyTarget(entry)

                -- Aimbot target selection
                if Settings.AimbotEnabled and isEnemy and isAliveTarget then
                    local aimPart = getTargetPart(entry, Settings.AimPart)
                    if aimPart and aimPart.Parent then
                        local sp, onScreen = cam:WorldToViewportPoint(aimPart.Position)
                        if onScreen and sp.Z > 0 then
                            local d2 = (Vector2.new(sp.X, sp.Y) - aimOrigin2D).Magnitude
                            if d2 < bestAimDist2D and isPartVisible(cam, aimPart, model) then
                                bestAimDist2D = d2
                                bestAimPart = aimPart
                                bestAimScreen = Vector2.new(sp.X, sp.Y)
                            end
                        end
                    end
                end

                -- ESP Rendering
                local showThis = Settings.ESPEnabled and isAliveTarget and (isEnemy or Settings.ShowTeammates)
                if not showThis then
                    hideESP(entry.esp)
                else
                    local headPos = entry.head.Position
                    local dist3D = (cam.CFrame.Position - headPos).Magnitude
                    local topWorld = headPos + Vector3.new(0, 0.85, 0)
                    local botWorld = entry.root.Position - Vector3.new(0, 2.8, 0)
                    local top2D, topVis = cam:WorldToViewportPoint(topWorld)
                    local bot2D, botVis = cam:WorldToViewportPoint(botWorld)

                    if (topVis or botVis) and top2D.Z > 0 and bot2D.Z > 0 then
                        local h = math.max(12, math.abs(bot2D.Y - top2D.Y))
                        local w = h * 0.58
                        local x = top2D.X - w * 0.5
                        local y = math.min(top2D.Y, bot2D.Y)
                        local col = isEnemy and Color3.fromRGB(255, 75, 75) or Color3.fromRGB(80, 235, 140)

                        local esp = entry.esp
                        if Settings.ESPBox then
                            esp.BoxOutline.Size = Vector2.new(w, h)
                            esp.BoxOutline.Position = Vector2.new(x, y)
                            esp.BoxOutline.Visible = true

                            esp.Box.Size = Vector2.new(w, h)
                            esp.Box.Position = Vector2.new(x, y)
                            esp.Box.Color = col
                            esp.Box.Visible = true
                        else
                            esp.Box.Visible = false
                            esp.BoxOutline.Visible = false
                        end

                        if Settings.ESPHealth then
                            local hpFrac = math.clamp(entry.hum.Health / math.max(1, entry.hum.MaxHealth), 0, 1)
                            local barX = x - 5
                            esp.HpBg.From = Vector2.new(barX, y)
                            esp.HpBg.To = Vector2.new(barX, y + h)
                            esp.HpBg.Visible = true

                            esp.HpBar.From = Vector2.new(barX, y + h)
                            esp.HpBar.To = Vector2.new(barX, y + h - (h * hpFrac))
                            esp.HpBar.Color = Color3.fromRGB(math.floor(255 * (1 - hpFrac)), math.floor(255 * hpFrac), 60)
                            esp.HpBar.Visible = true
                        else
                            esp.HpBg.Visible = false
                            esp.HpBar.Visible = false
                        end

                        if Settings.ESPTracer then
                            esp.Tracer.From = Vector2.new(vp.X * 0.5, vp.Y)
                            esp.Tracer.To = Vector2.new(top2D.X, y + h)
                            esp.Tracer.Color = col
                            esp.Tracer.Visible = true
                        else
                            esp.Tracer.Visible = false
                        end

                        local nameTag = entry.isBot and ("[BOT] " .. entry.name) or entry.name
                        local infoParts = {nameTag}
                        if Settings.ESPDistance then
                            table.insert(infoParts, string.format("%dm", math.floor(dist3D)))
                        end
                        if Settings.ESPHealth then
                            table.insert(infoParts, string.format("%dHP", math.floor(entry.hum.Health)))
                        end
                        local wep = Settings.ESPWeapon and getWeaponName(model) or ""
                        if wep ~= "" then
                            table.insert(infoParts, wep)
                        end
                        esp.Label.Text = table.concat(infoParts, " | ")
                        esp.Label.Position = Vector2.new(top2D.X, y - 16)
                        esp.Label.Color = col
                        esp.Label.Visible = true
                    else
                        hideESP(entry.esp)
                    end
                end
            end
        end
    end

    -- Aimbot execution
    if Settings.AimbotEnabled and bestAimPart and isAimActive() then
        local smooth = math.max(1, Settings.AimSmooth)
        if Settings.AimMode == "Camera" or isMobile then
            local targetCF = CFrame.lookAt(cam.CFrame.Position, bestAimPart.Position)
            cam.CFrame = cam.CFrame:Lerp(targetCF, 1 / smooth)
        elseif bestAimScreen and type(mousemoverel) == "function" then
            local delta = bestAimScreen - aimOrigin2D
            mousemoverel(delta.X / smooth, delta.Y / smooth)
        end
    end
end))
