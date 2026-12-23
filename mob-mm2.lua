--// Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer

--// Variables
local Murderer, Sheriff = nil, nil
local roles = {}
local highlightedPlayers = {}
local currentTween = nil
local Connections = {}
local shootConnection = nil
local hasResetThisBag = false

local SelectedTargets = {}
local FlingActive = false
local FlingMurdererActive = false
local FlingSheriffActive = false
getgenv().OldPos = nil
getgenv().FPDH = workspace.FallenPartsDestroyHeight

local Flying = false
local FlySpeed = 50
local BodyGyro, BodyVelocity

local Config = {
    AutoFarm = false,
    FarmMode = "Nearest",
    AutoGrab = false,
    DodgeKnife = false,
    Chams = false,
    GunCham = false,
    KillAura = false,
    AuraDistance = 15,
    KillAll = false,
    SilentAim = false,
    AutoShoot = false,
    BlatantKill = false,
    WalkSpeed = false,
    WalkSpeedValue = 22,
    AntiFling = false,
    Noclip = false,
    AutoReset = false,
    Fly = false,
    AntiAFK = false,
    ShowSilentAimButton = true
}

-- Mettre à true pour réactiver la limite Elite (non-elite = 40, elite = 50)
local ENFORCE_ELITE_LIMIT = false

-- ====================== NOUVEL AUTOFARM STABLE ======================
local AF = {
    Speed = 23,
    Height = 1.7,
    MaxDistance = 350,
    TouchRange = 4.8,
    Enabled = false,
    Connections = {},
    CurrentTween = nil,
    LastCoin = nil,
    Character = nil,
    Humanoid = nil,
    HRP = nil
}

local function AF_UpdateCharacter()
    AF.Character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
    AF.Humanoid = AF.Character:WaitForChild("Humanoid")
    AF.HRP = AF.Character:WaitForChild("HumanoidRootPart")
end

local function AF_IsAlive()
    return AF.Humanoid and AF.Humanoid.Health > 0 and AF.HRP and AF.HRP.Parent
end

local function AF_GetCoinContainer()
    for _, model in ipairs(workspace:GetChildren()) do
        if model:IsA("Model") and not string.find(string.lower(model.Name), "lobby") then
            local container = model:FindFirstChild("CoinContainer")
            if container then
                return container
            end
        end
    end
    return nil
end

local function AF_IsValidCoin(coin)
    if not coin or not coin.Parent then return false end
    if coin.Name ~= "Coin_Server" then return false end
    if coin:GetAttribute("Collected") == true then return false end
    if not coin:FindFirstChild("TouchInterest") and not coin:FindFirstChildWhichIsA("TouchTransmitter") then
        return false
    end
    return true
end

local function AF_GetCoinPosition(coin)
    local visual = coin:FindFirstChild("CoinVisual")
    return visual and visual.Position or coin.Position
end

local function AF_AddBodyVelocity()
    if not AF.HRP then return end
    if AF.HRP:FindFirstChild("AF_BV") then return end
    local bv = Instance.new("BodyVelocity")
    bv.Name = "AF_BV"
    bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    bv.Velocity = Vector3.zero
    bv.Parent = AF.HRP
end

local function AF_RemoveBodyVelocity()
    if AF.HRP then
        local bv = AF.HRP:FindFirstChild("AF_BV")
        if bv then bv:Destroy() end
    end
end

local function AF_GoTo(coin)
    if not AF_IsAlive() or not AF_IsValidCoin(coin) then return end

    local pos = AF_GetCoinPosition(coin)
    local targetCFrame = CFrame.new(pos + Vector3.new(0, AF.Height, 0))
    local distance = (AF.HRP.Position - pos).Magnitude
    local duration = math.clamp(distance / AF.Speed, 0.25, 4.2)

    if AF.CurrentTween then
        AF.CurrentTween:Cancel()
        AF.CurrentTween = nil
    end

    AF_AddBodyVelocity()

    local tweenInfo = TweenInfo.new(duration, Enum.EasingStyle.Linear)
    AF.CurrentTween = TweenService:Create(AF.HRP, tweenInfo, {CFrame = targetCFrame})
    AF.CurrentTween:Play()

    local startTime = tick()
    while AF.CurrentTween and AF.CurrentTween.PlaybackState == Enum.PlaybackState.Playing do
        if not AF.Enabled or not AF_IsAlive() or not AF_IsValidCoin(coin) then
            AF.CurrentTween:Cancel()
            break
        end

        -- Force collect si proche
        if (AF.HRP.Position - pos).Magnitude <= AF.TouchRange then
            pcall(function()
                firetouchinterest(coin, AF.HRP, 0)
                task.wait(0.05)
                firetouchinterest(coin, AF.HRP, 1)
            end)
        end

        if tick() - startTime > duration + 1 then
            break
        end
        task.wait()
    end
    AF.CurrentTween = nil
end

local function AF_GetNearestCoin()
    local container = AF_GetCoinContainer()
    if not container or not AF_IsAlive() then return nil end

    local nearest = nil
    local nearestDist = AF.MaxDistance
    local valid = {}

    for _, coin in ipairs(container:GetChildren()) do
        if AF_IsValidCoin(coin) then
            local dist = (AF.HRP.Position - AF_GetCoinPosition(coin)).Magnitude
            if dist < nearestDist then
                nearestDist = dist
                nearest = coin
            end
            table.insert(valid, coin)
        end
    end

    if Config.FarmMode == "Randomize" and #valid > 0 then
        return valid[math.random(1, #valid)]
    end
    return nearest
end

local function StartAutoFarm()
    if AF.Enabled then return end
    AF.Enabled = true
    AF_UpdateCharacter()

    -- Se relance automatiquement après la mort
    table.insert(AF.Connections, LocalPlayer.CharacterAdded:Connect(function()
        task.wait(0.6)
        if AF.Enabled then
            AF_UpdateCharacter()
        end
    end))

    -- Boucle principale
    table.insert(AF.Connections, task.spawn(function()
        while AF.Enabled do
            if AF_IsAlive() then
                -- Gestion Auto Reset (bag full)
                local role = roles[LocalPlayer.Name]
                if role then
                    local coins = tonumber(role.Coins) or 0
                    local bagFull
                    if ENFORCE_ELITE_LIMIT then
                        -- Vérification Elite active (non-elite = 40, elite = 50)
                        local elite = LocalPlayer:GetAttribute("Elite")
                        bagFull = (elite ~= nil and coins >= 50) or (elite == nil and coins >= 40)
                    else
                        -- Vérification Elite désactivée : tout le monde peut collecter 50 pièces
                        bagFull = coins >= 50
                    end

                    if bagFull then
                        if Config.AutoReset and not hasResetThisBag then
                            hasResetThisBag = true
                            AF.Humanoid.Health = 0
                        end
                        task.wait(0.4)
                    else
                        hasResetThisBag = false

                        local coin = AF_GetNearestCoin()
                        if coin and coin ~= AF.LastCoin then
                            AF.LastCoin = coin
                            AF_GoTo(coin)
                        else
                            task.wait(0.3)
                        end
                    end
                else
                    task.wait(0.3)
                end
            else
                task.wait(0.5)
            end
            task.wait(0.05)
        end
    end))
end

local function StopAutoFarm()
    if not AF.Enabled then return end
    AF.Enabled = false

    if AF.CurrentTween then
        AF.CurrentTween:Cancel()
        AF.CurrentTween = nil
    end

    AF_RemoveBodyVelocity()
    AF.LastCoin = nil

    for _, conn in ipairs(AF.Connections) do
        if typeof(conn) == "RBXScriptConnection" then
            conn:Disconnect()
        elseif typeof(conn) == "thread" then
            pcall(task.cancel, conn)
        end
    end
    table.clear(AF.Connections)
end
-- ====================== FIN NOUVEL AUTOFARM ======================

--// Utils
local function Notify(text)
    game:GetService("StarterGui"):SetCore("SendNotification", {
        Title = "The cat factory",
        Text = text,
        Duration = 3
    })
end

local function Equip(toolName)
    local char = LocalPlayer.Character
    if not char then return end
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    local tool = LocalPlayer.Backpack:FindFirstChild(toolName)
    if humanoid and tool then humanoid:EquipTool(tool) end
end

local function TargetModel(target)
    for _, model in pairs(workspace:GetChildren()) do
        if model:IsA("Model") and not string.find(string.lower(model.Name), "lobby") then
            if target == "CoinContainer" and model:FindFirstChild("CoinContainer") then return model.CoinContainer
            elseif target == "Spawns" and model:FindFirstChild("Spawns") then return model.Spawns end
        end
    end
end

local function findGunDrop()
    local spawns = TargetModel("Spawns")
    if spawns and spawns.Parent then return spawns.Parent:FindFirstChild("GunDrop") end
end

local function IsAlive(player)
    local role = roles[player.Name]
    if not role then return false end
    if not role.Killed and not role.Dead then return true end
    if player.Character and player.Character:FindFirstChild("HumanoidCloned") then return true end
    return false
end

local function Fetch(itemName)
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Backpack:FindFirstChild(itemName) or (player.Character and player.Character:FindFirstChild(itemName)) then
            return player.Name
        end
    end
end

local function TrackCoinBag()
    local role = roles[LocalPlayer.Name]
    if not role then return false end
    local coins = tonumber(role.Coins) or 0
    if ENFORCE_ELITE_LIMIT then
        -- Vérification Elite active (non-elite = 40, elite = 50)
        local elite = LocalPlayer:GetAttribute("Elite")
        return (elite ~= nil and coins >= 50) or (elite == nil and coins >= 40)
    end
    -- Vérification Elite désactivée : tout le monde peut collecter 50 pièces
    return coins >= 50
end

local function tween_teleport(cf, speed)
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    if currentTween then currentTween:Cancel() end
    hrp.AssemblyLinearVelocity = Vector3.zero
    local dist = (hrp.Position - cf.Position).Magnitude
    local time = math.clamp(dist / speed, 0.1, 4)
    currentTween = TweenService:Create(hrp, TweenInfo.new(time, Enum.EasingStyle.Linear), {CFrame = cf})
    currentTween:Play()
end

local function isPlayerVisible(player)
    local char = LocalPlayer.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return false end
    if not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then return false end
    local origin = char.HumanoidRootPart.Position
    local target = player.Character.HumanoidRootPart.Position
    local direction = (target - origin).Unit * 80
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {char}
    local result = workspace:Raycast(origin, direction, params)
    return not result or result.Instance:IsDescendantOf(player.Character)
end

local function ShootMurderer(isBlatant)
    local player = LocalPlayer
    if not player then return end
    local Gun = player.Backpack:FindFirstChild("Gun") or (player.Character and player.Character:FindFirstChild("Gun"))
    if not Gun then return end
    if not Murderer then return end
    local murderer = Players:FindFirstChild(Murderer)
    if not murderer or not murderer.Character then return end
    local murdererHRP = murderer.Character:FindFirstChild("HumanoidRootPart")
    local murdererHum = murderer.Character:FindFirstChild("Humanoid")
    if not murdererHRP or not murdererHum then return end

    local velocity = murdererHRP.AssemblyLinearVelocity or Vector3.zero
    local moveDir = murdererHum.MoveDirection or Vector3.zero
    local predictedPos = murdererHRP.Position + (velocity * Vector3.new(0, 0.5, 0)) * (2.8 / 15) + moveDir * 2.8

    local ohCFrame1, ohCFrame2 = nil, CFrame.new(predictedPos)
    local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    if isBlatant then
        local rootAttachment = murdererHRP:FindFirstChild("RootAttachment")
        ohCFrame1 = rootAttachment and (rootAttachment.WorldCFrame * CFrame.new(0, 2, 0)) or murdererHRP.CFrame
    else
        local gunShoulder = hrp:FindFirstChild("GunShoulderAttachment")
        ohCFrame1 = gunShoulder and gunShoulder.WorldCFrame or hrp.CFrame
    end

    if Gun:FindFirstChild("Handle") and Gun.Handle:FindFirstChild("Reload") and not Gun.Handle.Reload.Playing then
        local shootEvent = workspace:FindFirstChild(player.Name) and workspace[player.Name]:FindFirstChild("Gun") and workspace[player.Name].Gun:FindFirstChild("Shoot")
        if shootEvent then
            shootEvent:FireServer(ohCFrame1, ohCFrame2)
        elseif Gun:FindFirstChild("Shoot") then
            Gun.Shoot:FireServer(ohCFrame1, ohCFrame2)
        end
    end
end

local function SkidFling(TargetPlayer)
    local Character = LocalPlayer.Character
    local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
    local RootPart = Humanoid and Humanoid.RootPart
    local TCharacter = TargetPlayer.Character
    if not TCharacter then return end

    local THumanoid = TCharacter:FindFirstChildOfClass("Humanoid")
    local TRootPart = THumanoid and THumanoid.RootPart
    local THead = TCharacter:FindFirstChild("Head")
    local Accessory = TCharacter:FindFirstChildOfClass("Accessory")
    local Handle = Accessory and Accessory:FindFirstChild("Handle")

    if Character and Humanoid and RootPart then
        if RootPart.Velocity.Magnitude < 50 then getgenv().OldPos = RootPart.CFrame end
        if THumanoid and THumanoid.Sit then return end

        if THead then workspace.CurrentCamera.CameraSubject = THead
        elseif Handle then workspace.CurrentCamera.CameraSubject = Handle
        elseif THumanoid and TRootPart then workspace.CurrentCamera.CameraSubject = THumanoid end

        if not TCharacter:FindFirstChildWhichIsA("BasePart") then return end

        local function FPos(BasePart, Pos, Ang)
            RootPart.CFrame = CFrame.new(BasePart.Position) * Pos * Ang
            Character:SetPrimaryPartCFrame(CFrame.new(BasePart.Position) * Pos * Ang)
            RootPart.Velocity = Vector3.new(9e7, 9e7 * 10, 9e7)
            RootPart.RotVelocity = Vector3.new(9e8, 9e8, 9e8)
        end

        local function SFBasePart(BasePart)
            local TimeToWait = 2.2
            local Time = tick()
            local Angle = 0
            repeat
                if RootPart and THumanoid then
                    if BasePart.Velocity.Magnitude < 50 then
                        Angle = Angle + 100
                        FPos(BasePart, CFrame.new(0, 1.5, 0) + THumanoid.MoveDirection * BasePart.Velocity.Magnitude / 1.25, CFrame.Angles(math.rad(Angle),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, -1.5, 0) + THumanoid.MoveDirection * BasePart.Velocity.Magnitude / 1.25, CFrame.Angles(math.rad(Angle),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, 1.5, 0) + THumanoid.MoveDirection * BasePart.Velocity.Magnitude / 1.25, CFrame.Angles(math.rad(Angle),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, -1.5, 0) + THumanoid.MoveDirection * BasePart.Velocity.Magnitude / 1.25, CFrame.Angles(math.rad(Angle),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, 1.5, 0) + THumanoid.MoveDirection, CFrame.Angles(math.rad(Angle),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, -1.5, 0) + THumanoid.MoveDirection, CFrame.Angles(math.rad(Angle),0,0))
                        task.wait()
                    else
                        FPos(BasePart, CFrame.new(0, 1.5, THumanoid.WalkSpeed), CFrame.Angles(math.rad(90),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, -1.5, -THumanoid.WalkSpeed), CFrame.Angles(0,0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, 1.5, THumanoid.WalkSpeed), CFrame.Angles(math.rad(90),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, -1.5, 0), CFrame.Angles(math.rad(90),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, -1.5, 0), CFrame.Angles(0,0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, -1.5, 0), CFrame.Angles(math.rad(90),0,0))
                        task.wait()
                        FPos(BasePart, CFrame.new(0, -1.5, 0), CFrame.Angles(0,0,0))
                        task.wait()
                    end
                end
            until tick() - Time >= TimeToWait
        end

        workspace.FallenPartsDestroyHeight = 0/0
        local BV = Instance.new("BodyVelocity")
        BV.Parent = RootPart
        BV.Velocity = Vector3.zero
        BV.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)

        if TRootPart then SFBasePart(TRootPart)
        elseif THead then SFBasePart(THead)
        elseif Handle then SFBasePart(Handle) end

        BV:Destroy()
        Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
        workspace.CurrentCamera.CameraSubject = Humanoid

        if getgenv().OldPos then
            repeat
                RootPart.CFrame = getgenv().OldPos * CFrame.new(0, .5, 0)
                Character:SetPrimaryPartCFrame(getgenv().OldPos * CFrame.new(0, .5, 0))
                Humanoid:ChangeState("GettingUp")
                for _, part in pairs(Character:GetChildren()) do
                    if part:IsA("BasePart") then
                        part.Velocity, part.RotVelocity = Vector3.zero, Vector3.zero
                    end
                end
                task.wait()
            until (RootPart.Position - getgenv().OldPos.p).Magnitude < 25
            workspace.FallenPartsDestroyHeight = getgenv().FPDH
        end
    end
end

local function StartFly()
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not humanoid then return end

    BodyGyro = Instance.new("BodyGyro")
    BodyGyro.P = 9e4
    BodyGyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
    BodyGyro.CFrame = hrp.CFrame
    BodyGyro.Parent = hrp

    BodyVelocity = Instance.new("BodyVelocity")
    BodyVelocity.Velocity = Vector3.zero
    BodyVelocity.MaxForce = Vector3.new(9e9, 9e9, 9e9)
    BodyVelocity.Parent = hrp
    humanoid.PlatformStand = true

    Connections.Fly = RunService.RenderStepped:Connect(function()
        if not Flying or not hrp or not hrp.Parent then return end
        local camera = workspace.CurrentCamera
        local direction = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then direction = direction + camera.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then direction = direction - camera.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then direction = direction - camera.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then direction = direction + camera.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then direction = direction + Vector3.new(0,1,0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then direction = direction - Vector3.new(0,1,0) end
        if direction.Magnitude > 0 then direction = direction.Unit * FlySpeed end
        BodyVelocity.Velocity = direction
        BodyGyro.CFrame = camera.CFrame
    end)
end

local function StopFly()
    if Connections.Fly then Connections.Fly:Disconnect() Connections.Fly = nil end
    if BodyGyro then BodyGyro:Destroy() BodyGyro = nil end
    if BodyVelocity then BodyVelocity:Destroy() BodyVelocity = nil end
    local char = LocalPlayer.Character
    if char and char:FindFirstChildOfClass("Humanoid") then
        char:FindFirstChildOfClass("Humanoid").PlatformStand = false
    end
end

local function ManageChams()
    for _, player in pairs(Players:GetPlayers()) do
        if player == LocalPlayer or not player.Character then continue end
        local hl = player.Character:FindFirstChild("VertexHighlight")
        if not hl then
            hl = Instance.new("Highlight")
            hl.Name = "VertexHighlight"
            hl.FillTransparency = 0.45
            hl.OutlineTransparency = 0
            hl.Parent = player.Character
            highlightedPlayers[player] = hl
        end
        if IsAlive(player) then
            local role = roles[player.Name]
            if role then
                if role.Role == "Murderer" then
                    hl.FillColor = Color3.fromRGB(255, 60, 60)
                    hl.OutlineColor = Color3.fromRGB(180, 0, 0)
                elseif role.Role == "Sheriff" or role.Role == "Hero" then
                    hl.FillColor = Color3.fromRGB(60, 120, 255)
                    hl.OutlineColor = Color3.fromRGB(0, 60, 200)
                else
                    hl.FillColor = Color3.fromRGB(80, 255, 130)
                    hl.OutlineColor = Color3.fromRGB(0, 180, 70)
                end
            end
        else
            hl.FillColor = Color3.fromRGB(160, 160, 160)
            hl.OutlineColor = Color3.fromRGB(100, 100, 100)
        end
    end
end

--==================== UI MOBILE (améliorée) ====================--
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "TheCatFactory"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent = game:GetService("CoreGui")

local function Corner(parent, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 10)
    c.Parent = parent
    return c
end

local function Stroke(parent, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or Color3.fromRGB(55, 60, 85)
    s.Thickness = thickness or 1
    s.Parent = parent
    return s
end

local function MakeDraggable(handle, target, onClick)
    local dragging = false
    local dragInput = nil
    local dragStart = nil
    local startPos = nil
    local moved = false

    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            moved = false
            dragStart = input.Position
            startPos = target.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    if onClick and not moved then
                        onClick()
                    end
                end
            end)
        end
    end)

    handle.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if input == dragInput and dragging then
            local delta = input.Position - dragStart
            if delta.Magnitude > 6 then moved = true end
            if moved then
                target.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + delta.X,
                    startPos.Y.Scale, startPos.Y.Offset + delta.Y
                )
            end
        end
    end)
end

-- Bouton flottant MENU (ouvrir/fermer + draggable)
local MenuBtn = Instance.new("TextButton")
MenuBtn.Name = "MenuBtn"
MenuBtn.Size = UDim2.new(0, 58, 0, 58)
MenuBtn.Position = UDim2.new(0, 14, 0.5, -90)
MenuBtn.BackgroundColor3 = Color3.fromRGB(108, 140, 255)
MenuBtn.Text = ""
MenuBtn.AutoButtonColor = false
MenuBtn.Active = true
MenuBtn.ZIndex = 60
MenuBtn.Parent = ScreenGui
Corner(MenuBtn, 18)
Stroke(MenuBtn, Color3.fromRGB(175, 195, 255), 2)

local MenuIcon = Instance.new("TextLabel")
MenuIcon.Size = UDim2.new(1, 0, 0, 34)
MenuIcon.Position = UDim2.new(0, 0, 0, 6)
MenuIcon.BackgroundTransparency = 1
MenuIcon.Text = "☰"
MenuIcon.TextColor3 = Color3.fromRGB(255, 255, 255)
MenuIcon.Font = Enum.Font.GothamBold
MenuIcon.TextSize = 24
MenuIcon.ZIndex = 61
MenuIcon.Parent = MenuBtn

local MenuText = Instance.new("TextLabel")
MenuText.Size = UDim2.new(1, 0, 0, 14)
MenuText.Position = UDim2.new(0, 0, 1, -18)
MenuText.BackgroundTransparency = 1
MenuText.Text = "MENU"
MenuText.TextColor3 = Color3.fromRGB(235, 240, 255)
MenuText.Font = Enum.Font.GothamBold
MenuText.TextSize = 9
MenuText.ZIndex = 61
MenuText.Parent = MenuBtn

-- Bouton flottant Silent Aim (rapide)
local SilentAimBtn = Instance.new("TextButton")
SilentAimBtn.Name = "SilentAimBtn"
SilentAimBtn.Size = UDim2.new(0, 58, 0, 40)
SilentAimBtn.Position = UDim2.new(0, 14, 0.5, -24)
SilentAimBtn.BackgroundColor3 = Color3.fromRGB(45, 48, 62)
SilentAimBtn.Text = ""
SilentAimBtn.AutoButtonColor = false
SilentAimBtn.Active = true
SilentAimBtn.ZIndex = 60
SilentAimBtn.Visible = Config.ShowSilentAimButton
SilentAimBtn.Parent = ScreenGui
Corner(SilentAimBtn, 14)
local SilentAimStroke = Stroke(SilentAimBtn, Color3.fromRGB(80, 85, 110), 1)

local SilentAimBtnTitle = Instance.new("TextLabel")
SilentAimBtnTitle.Size = UDim2.new(1, 0, 0, 16)
SilentAimBtnTitle.Position = UDim2.new(0, 0, 0, 5)
SilentAimBtnTitle.BackgroundTransparency = 1
SilentAimBtnTitle.Text = "AIM"
SilentAimBtnTitle.TextColor3 = Color3.fromRGB(235, 238, 255)
SilentAimBtnTitle.Font = Enum.Font.GothamBold
SilentAimBtnTitle.TextSize = 12
SilentAimBtnTitle.ZIndex = 61
SilentAimBtnTitle.Parent = SilentAimBtn

local SilentAimBtnState = Instance.new("TextLabel")
SilentAimBtnState.Size = UDim2.new(1, 0, 0, 14)
SilentAimBtnState.Position = UDim2.new(0, 0, 1, -17)
SilentAimBtnState.BackgroundTransparency = 1
SilentAimBtnState.Text = "OFF"
SilentAimBtnState.TextColor3 = Color3.fromRGB(255, 120, 120)
SilentAimBtnState.Font = Enum.Font.GothamBold
SilentAimBtnState.TextSize = 9
SilentAimBtnState.ZIndex = 61
SilentAimBtnState.Parent = SilentAimBtn

-- Main window
local Main = Instance.new("Frame")
Main.Name = "Main"
Main.AnchorPoint = Vector2.new(0.5, 0.5)
Main.Size = UDim2.new(0.92, 0, 0.84, 0)
Main.Position = UDim2.new(0.5, 0, 0.5, 0)
Main.BackgroundColor3 = Color3.fromRGB(18, 19, 26)
Main.BorderSizePixel = 0
Main.Active = true
Main.Visible = true
Main.Parent = ScreenGui
Corner(Main, 16)
Stroke(Main, Color3.fromRGB(55, 60, 85), 1.2)

local MainLimit = Instance.new("UISizeConstraint")
MainLimit.MinSize = Vector2.new(290, 330)
MainLimit.MaxSize = Vector2.new(430, 560)
MainLimit.Parent = Main

-- Drag main via title bar
local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 48)
TitleBar.BackgroundColor3 = Color3.fromRGB(26, 28, 38)
TitleBar.BorderSizePixel = 0
TitleBar.Parent = Main
Corner(TitleBar, 16)

local TitleFix = Instance.new("Frame")
TitleFix.Size = UDim2.new(1, 0, 0, 14)
TitleFix.Position = UDim2.new(0, 0, 1, -14)
TitleFix.BackgroundColor3 = Color3.fromRGB(26, 28, 38)
TitleFix.BorderSizePixel = 0
TitleFix.Parent = TitleBar

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -100, 0, 20)
Title.Position = UDim2.new(0, 14, 0, 6)
Title.BackgroundTransparency = 1
Title.Text = "The cat factory"
Title.TextColor3 = Color3.fromRGB(240, 242, 255)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 16
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = TitleBar

local Subtitle = Instance.new("TextLabel")
Subtitle.Size = UDim2.new(1, -100, 0, 14)
Subtitle.Position = UDim2.new(0, 14, 0, 27)
Subtitle.BackgroundTransparency = 1
Subtitle.Text = "Mobile UI • MENU pour ouvrir/fermer"
Subtitle.TextColor3 = Color3.fromRGB(140, 145, 175)
Subtitle.Font = Enum.Font.Gotham
Subtitle.TextSize = 10
Subtitle.TextXAlignment = Enum.TextXAlignment.Left
Subtitle.Parent = TitleBar

local Close = Instance.new("TextButton")
Close.Size = UDim2.new(0, 36, 0, 36)
Close.Position = UDim2.new(1, -44, 0.5, -18)
Close.BackgroundColor3 = Color3.fromRGB(45, 36, 42)
Close.Text = "✕"
Close.TextColor3 = Color3.fromRGB(255, 100, 110)
Close.Font = Enum.Font.GothamBold
Close.TextSize = 15
Close.Parent = TitleBar
Corner(Close, 10)

Close.MouseButton1Click:Connect(function()
    Main.Visible = false -- masque seulement (les boutons flottants restent)
end)

MakeDraggable(TitleBar, Main, nil)
MakeDraggable(MenuBtn, MenuBtn, function()
    Main.Visible = not Main.Visible
end)

-- Tabs (scroll horizontal)
local TabBar = Instance.new("ScrollingFrame")
TabBar.Size = UDim2.new(1, -16, 0, 40)
TabBar.Position = UDim2.new(0, 8, 0, 56)
TabBar.BackgroundTransparency = 1
TabBar.BorderSizePixel = 0
TabBar.ScrollBarThickness = 2
TabBar.ScrollBarImageColor3 = Color3.fromRGB(100, 110, 150)
TabBar.ScrollingDirection = Enum.ScrollingDirection.X
TabBar.CanvasSize = UDim2.new(0, 0, 0, 0)
TabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
TabBar.Parent = Main

local TabLayout = Instance.new("UIListLayout")
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.Padding = UDim.new(0, 6)
TabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
TabLayout.Parent = TabBar

local Pages = {}
local CurrentPage = nil

local function CreateTab(name)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 72, 0, 34)
    btn.BackgroundColor3 = Color3.fromRGB(34, 36, 48)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(185, 190, 215)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.AutoButtonColor = true
    btn.Parent = TabBar
    Corner(btn, 9)

    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, -16, 1, -108)
    page.Position = UDim2.new(0, 8, 0, 102)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = Color3.fromRGB(90, 100, 140)
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    page.Parent = Main

    local pad = Instance.new("UIPadding")
    pad.PaddingBottom = UDim.new(0, 8)
    pad.Parent = page

    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 8)
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = page

    Pages[name] = {Button = btn, Page = page}

    btn.MouseButton1Click:Connect(function()
        if CurrentPage and Pages[CurrentPage] then
            Pages[CurrentPage].Page.Visible = false
            Pages[CurrentPage].Button.BackgroundColor3 = Color3.fromRGB(34, 36, 48)
            Pages[CurrentPage].Button.TextColor3 = Color3.fromRGB(185, 190, 215)
        end
        CurrentPage = name
        page.Visible = true
        btn.BackgroundColor3 = Color3.fromRGB(108, 140, 255)
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    end)

    return page
end

local function CreateToggle(parent, name, default, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 42)
    frame.BackgroundColor3 = Color3.fromRGB(28, 30, 40)
    frame.BorderSizePixel = 0
    frame.Parent = parent
    Corner(frame, 10)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -72, 1, 0)
    label.Position = UDim2.new(0, 12, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = name
    label.TextColor3 = Color3.fromRGB(225, 228, 245)
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextWrapped = true
    label.Parent = frame

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 50, 0, 28)
    btn.Position = UDim2.new(1, -58, 0.5, -14)
    btn.BackgroundColor3 = default and Color3.fromRGB(76, 217, 123) or Color3.fromRGB(58, 60, 75)
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.Parent = frame
    Corner(btn, 14)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 22, 0, 22)
    knob.Position = default and UDim2.new(1, -25, 0.5, -11) or UDim2.new(0, 3, 0.5, -11)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.Parent = btn
    Corner(knob, 11)

    local state = default
    local function setVisual(v)
        state = v
        btn.BackgroundColor3 = state and Color3.fromRGB(76, 217, 123) or Color3.fromRGB(58, 60, 75)
        TweenService:Create(knob, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Position = state and UDim2.new(1, -25, 0.5, -11) or UDim2.new(0, 3, 0.5, -11)
        }):Play()
    end

    btn.MouseButton1Click:Connect(function()
        setVisual(not state)
        callback(state)
    end)

    return {
        Set = function(v, fireCallback)
            setVisual(v)
            if fireCallback then callback(v) end
        end,
        Get = function() return state end
    }
end

local function CreateButton(parent, name, callback, color)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 42)
    btn.BackgroundColor3 = color or Color3.fromRGB(38, 42, 58)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(235, 238, 250)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.AutoButtonColor = true
    btn.Parent = parent
    Corner(btn, 10)
    Stroke(btn, Color3.fromRGB(65, 72, 100), 1)
    btn.MouseButton1Click:Connect(callback)
    return btn
end

local function CreateSlider(parent, name, min, max, default, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 62)
    frame.BackgroundColor3 = Color3.fromRGB(28, 30, 40)
    frame.BorderSizePixel = 0
    frame.Parent = parent
    Corner(frame, 10)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 0, 22)
    label.Position = UDim2.new(0, 12, 0, 8)
    label.BackgroundTransparency = 1
    label.Text = name .. ": " .. tostring(default)
    label.TextColor3 = Color3.fromRGB(225, 228, 245)
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = frame

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, -24, 0, 8)
    bar.Position = UDim2.new(0, 12, 0, 40)
    bar.BackgroundColor3 = Color3.fromRGB(50, 54, 72)
    bar.BorderSizePixel = 0
    bar.Parent = frame
    Corner(bar, 4)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default - min) / math.max(max - min, 1), 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(108, 140, 255)
    fill.BorderSizePixel = 0
    fill.Parent = bar
    Corner(fill, 4)

    local hit = Instance.new("TextButton")
    hit.Size = UDim2.new(1, 16, 0, 32)
    hit.Position = UDim2.new(0, -8, 0.5, -16)
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.Parent = bar

    local dragging = false
    local function updateFromInput(input)
        local rel = math.clamp((input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        local value = math.floor(min + (max - min) * rel + 0.5)
        value = math.clamp(value, min, max)
        fill.Size = UDim2.new((value - min) / math.max(max - min, 1), 0, 1, 0)
        label.Text = name .. ": " .. tostring(value)
        callback(value)
    end

    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            updateFromInput(input)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            updateFromInput(input)
        end
    end)
end

local function CreateLabel(parent, text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 20)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.fromRGB(150, 155, 185)
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = parent
    return lbl
end

-- Pages
local MainPage = CreateTab("Main")
local CombatPage = CreateTab("Combat")
local MovePage = CreateTab("Move")
local VisualPage = CreateTab("Visual")
local TPPage = CreateTab("TP")
local FlingPage = CreateTab("Fling")
local SettingPage = CreateTab("Setting")

Pages["Main"].Button.BackgroundColor3 = Color3.fromRGB(108, 140, 255)
Pages["Main"].Button.TextColor3 = Color3.fromRGB(255, 255, 255)
Pages["Main"].Page.Visible = true
CurrentPage = "Main"

-- Silent Aim centralisé (évite les doublons)
local SilentAimToggleRef = nil

local function UpdateSilentAimButton()
    local on = Config.SilentAim
    SilentAimBtn.BackgroundColor3 = on and Color3.fromRGB(50, 170, 95) or Color3.fromRGB(45, 48, 62)
    SilentAimBtnState.Text = on and "ON" or "OFF"
    SilentAimBtnState.TextColor3 = on and Color3.fromRGB(210, 255, 225) or Color3.fromRGB(255, 120, 120)
    SilentAimStroke.Color = on and Color3.fromRGB(120, 255, 160) or Color3.fromRGB(80, 85, 110)
end

local function SetSilentAim(state, fromToggle)
    Config.SilentAim = state and true or false
    UpdateSilentAimButton()

    if SilentAimToggleRef and not fromToggle then
        SilentAimToggleRef.Set(Config.SilentAim, false)
    end

    if Config.SilentAim then
        if Connections.Silent then Connections.Silent:Disconnect() Connections.Silent = nil end
        Connections.Silent = RunService.Heartbeat:Connect(function()
            if not Config.SilentAim or Sheriff ~= LocalPlayer.Name then return end
            local char = LocalPlayer.Character
            if not char then return end
            local gun = char:FindFirstChild("Gun")
            if gun and not shootConnection then
                shootConnection = gun.Activated:Connect(function() ShootMurderer(false) end)
            elseif not gun and shootConnection then
                shootConnection:Disconnect()
                shootConnection = nil
            end
        end)
    else
        if Connections.Silent then Connections.Silent:Disconnect() Connections.Silent = nil end
        if shootConnection then shootConnection:Disconnect() shootConnection = nil end
    end
end

MakeDraggable(SilentAimBtn, SilentAimBtn, function()
    SetSilentAim(not Config.SilentAim, false)
end)

--======== MAIN PAGE ========--
CreateToggle(MainPage, "Auto Farm", false, function(v)
    Config.AutoFarm = v
    if v then
        StartAutoFarm()
    else
        StopAutoFarm()
    end
end)

CreateToggle(MainPage, "Farm Mode: Nearest", true, function(v)
    Config.FarmMode = v and "Nearest" or "Randomize"
end)

CreateToggle(MainPage, "Auto Reset (bag full)", false, function(v)
    Config.AutoReset = v
end)

CreateToggle(MainPage, "Auto Grab Gun", false, function(v)
    Config.AutoGrab = v
    if v then
        Connections.Grab = RunService.Heartbeat:Connect(function()
            if not Config.AutoGrab then return end
            pcall(function()
                if Murderer and Murderer ~= LocalPlayer.Name and IsAlive(LocalPlayer) and findGunDrop() then
                    local drop = findGunDrop()
                    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                    if drop and hrp then drop.CFrame = hrp.CFrame end
                end
            end)
        end)
    else
        if Connections.Grab then Connections.Grab:Disconnect() Connections.Grab = nil end
    end
end)

CreateToggle(MainPage, "Dodge Knife", false, function(v)
    Config.DodgeKnife = v
    if v then
        Connections.Dodge = RunService.Heartbeat:Connect(function()
            if not Config.DodgeKnife then return end
            pcall(function()
                for _, obj in pairs(workspace:GetChildren()) do
                    if obj.Name == "ThrowingKnife" then
                        local blade = obj:FindFirstChild("BladePosition")
                        if blade and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
                            if (blade.Position - LocalPlayer.Character.HumanoidRootPart.Position).Magnitude <= 16 then
                                local old = LocalPlayer.Character.HumanoidRootPart.CFrame
                                LocalPlayer.Character.HumanoidRootPart.CFrame = old + Vector3.new(0, 90, 0)
                                task.wait(0.18)
                                if LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
                                    LocalPlayer.Character.HumanoidRootPart.CFrame = old
                                end
                            end
                        end
                    end
                end
            end)
        end)
    else
        if Connections.Dodge then Connections.Dodge:Disconnect() Connections.Dodge = nil end
    end
end)

--======== COMBAT PAGE ========--
CreateToggle(CombatPage, "Kill Aura", false, function(v)
    Config.KillAura = v
    if v then
        Connections.Aura = RunService.Heartbeat:Connect(function()
            if not Config.KillAura or Murderer ~= LocalPlayer.Name then return end
            pcall(function()
                local knife = LocalPlayer.Backpack:FindFirstChild("Knife") or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Knife"))
                if not knife then return end
                Equip("Knife")
                for _, player in pairs(Players:GetPlayers()) do
                    if player ~= LocalPlayer and IsAlive(player) and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
                        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                        if hrp then
                            local dist = (player.Character.HumanoidRootPart.Position - hrp.Position).Magnitude
                            if dist <= Config.AuraDistance then
                                LocalPlayer.Character.Knife.Events.HandleTouched:FireServer(player.Character.HumanoidRootPart)
                            end
                        end
                    end
                end
            end)
        end)
    else
        if Connections.Aura then Connections.Aura:Disconnect() Connections.Aura = nil end
    end
end)

CreateSlider(CombatPage, "Aura Distance", 5, 40, 15, function(v)
    Config.AuraDistance = v
end)

CreateToggle(CombatPage, "Auto Kill All", false, function(v)
    Config.KillAll = v
    if v then
        Connections.KillAll = RunService.Heartbeat:Connect(function()
            if not Config.KillAll or Murderer ~= LocalPlayer.Name then return end
            if TrackCoinBag() or not Config.AutoFarm then
                pcall(function()
                    Equip("Knife")
                    for _, player in pairs(Players:GetPlayers()) do
                        if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
                            LocalPlayer.Character.Knife.Events.HandleTouched:FireServer(player.Character.HumanoidRootPart)
                        end
                    end
                end)
            end
        end)
    else
        if Connections.KillAll then Connections.KillAll:Disconnect() Connections.KillAll = nil end
    end
end)

SilentAimToggleRef = CreateToggle(CombatPage, "Silent Aim", false, function(v)
    SetSilentAim(v, true)
end)

CreateToggle(CombatPage, "Show Silent Aim Button", true, function(v)
    Config.ShowSilentAimButton = v
    SilentAimBtn.Visible = v
end)

CreateToggle(CombatPage, "Auto Shoot Murderer", false, function(v)
    Config.AutoShoot = v
    if v then
        Connections.AutoShoot = RunService.Heartbeat:Connect(function()
            if not Config.AutoShoot or Sheriff ~= LocalPlayer.Name then return end
            if not Murderer then return end
            local murderer = Players:FindFirstChild(Murderer)
            if murderer and isPlayerVisible(murderer) and (TrackCoinBag() or not Config.AutoFarm) then
                Equip("Gun")
                ShootMurderer(false)
            end
        end)
    else
        if Connections.AutoShoot then Connections.AutoShoot:Disconnect() Connections.AutoShoot = nil end
    end
end)

CreateToggle(CombatPage, "Blatant Kill Murderer", false, function(v)
    Config.BlatantKill = v
    if v then
        Connections.Blatant = RunService.Heartbeat:Connect(function()
            if not Config.BlatantKill or Sheriff ~= LocalPlayer.Name then return end
            if TrackCoinBag() or not Config.AutoFarm then
                Equip("Gun")
                ShootMurderer(true)
            end
        end)
    else
        if Connections.Blatant then Connections.Blatant:Disconnect() Connections.Blatant = nil end
    end
end)

--======== MOVE PAGE ========--
CreateToggle(MovePage, "Fly", false, function(v)
    Config.Fly = v
    Flying = v
    if v then StartFly() else StopFly() end
end)

CreateSlider(MovePage, "Fly Speed", 20, 150, 50, function(v)
    FlySpeed = v
end)

CreateToggle(MovePage, "WalkSpeed", false, function(v)
    Config.WalkSpeed = v
    if v then
        Connections.Speed = RunService.Heartbeat:Connect(function()
            local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
            if hum then hum.WalkSpeed = Config.WalkSpeedValue end
        end)
    else
        if Connections.Speed then Connections.Speed:Disconnect() Connections.Speed = nil end
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hum then hum.WalkSpeed = 16 end
    end
end)

CreateSlider(MovePage, "Walk Speed Value", 16, 50, 22, function(v)
    Config.WalkSpeedValue = v
end)

CreateToggle(MovePage, "Noclip", false, function(v)
    Config.Noclip = v
    if v then
        Connections.Noclip = RunService.Stepped:Connect(function()
            if LocalPlayer.Character then
                for _, part in pairs(LocalPlayer.Character:GetDescendants()) do
                    if part:IsA("BasePart") then part.CanCollide = false end
                end
            end
        end)
    else
        if Connections.Noclip then Connections.Noclip:Disconnect() Connections.Noclip = nil end
    end
end)

CreateToggle(MovePage, "Anti Fling", false, function(v)
    Config.AntiFling = v
    if v then
        Connections.AntiFling = RunService.Stepped:Connect(function()
            for _, player in pairs(Players:GetPlayers()) do
                if player ~= LocalPlayer and player.Character then
                    for _, part in pairs(player.Character:GetDescendants()) do
                        if part:IsA("BasePart") then part.CanCollide = false end
                    end
                end
            end
        end)
    else
        if Connections.AntiFling then Connections.AntiFling:Disconnect() Connections.AntiFling = nil end
    end
end)

CreateToggle(MovePage, "Anti AFK", false, function(v)
    Config.AntiAFK = v
    if v then
        Connections.AntiAFK = LocalPlayer.Idled:Connect(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    else
        if Connections.AntiAFK then Connections.AntiAFK:Disconnect() Connections.AntiAFK = nil end
    end
end)

--======== VISUAL PAGE ========--
CreateToggle(VisualPage, "Player Chams", false, function(v)
    Config.Chams = v
    if v then
        Connections.Chams = RunService.Heartbeat:Connect(ManageChams)
    else
        if Connections.Chams then Connections.Chams:Disconnect() Connections.Chams = nil end
        for _, hl in pairs(highlightedPlayers) do if hl then hl:Destroy() end end
        table.clear(highlightedPlayers)
    end
end)

CreateToggle(VisualPage, "Gun Cham", false, function(v)
    Config.GunCham = v
    if v then
        Connections.GunCham = RunService.Heartbeat:Connect(function()
            local drop = findGunDrop()
            if drop and not drop:FindFirstChild("GunESP") then
                local hl = Instance.new("Highlight")
                hl.Name = "GunESP"
                hl.FillColor = Color3.fromRGB(100, 255, 50)
                hl.OutlineColor = Color3.fromRGB(0, 180, 0)
                hl.FillTransparency = 0.4
                hl.Parent = drop
            end
        end)
    else
        if Connections.GunCham then Connections.GunCham:Disconnect() Connections.GunCham = nil end
        local drop = findGunDrop()
        if drop and drop:FindFirstChild("GunESP") then drop.GunESP:Destroy() end
    end
end)

--======== TP PAGE ========--
CreateButton(TPPage, "TP Lobby", function()
    for _, folder in pairs(workspace:GetChildren()) do
        if string.find(string.lower(folder.Name), "lobby") then
            for _, obj in pairs(folder:GetDescendants()) do
                if obj:IsA("SpawnLocation") then
                    tween_teleport(CFrame.new(obj.Position + Vector3.new(0, 5, 0)), 6000)
                    return
                end
            end
        end
    end
    Notify("Lobby introuvable")
end)

CreateButton(TPPage, "TP Map", function()
    local spawns = TargetModel("Spawns")
    if not spawns then Notify("Map introuvable") return end
    for _, spawn in pairs(spawns:GetDescendants()) do
        if spawn:IsA("BasePart") or spawn:IsA("SpawnLocation") then
            tween_teleport(spawn.CFrame * CFrame.new(0, 5, 0), 6000)
            return
        end
    end
end)

CreateButton(TPPage, "TP Murderer", function()
    if not Murderer then return Notify("Pas de Murderer") end
    local plr = Players:FindFirstChild(Murderer)
    if plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") then
        LocalPlayer.Character.HumanoidRootPart.CFrame = plr.Character.HumanoidRootPart.CFrame
    end
end)

CreateButton(TPPage, "TP Sheriff", function()
    if not Sheriff then return Notify("Pas de Sheriff") end
    local plr = Players:FindFirstChild(Sheriff)
    if plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") then
        LocalPlayer.Character.HumanoidRootPart.CFrame = plr.Character.HumanoidRootPart.CFrame
    end
end)

--======== FLING PAGE ========--
CreateToggle(FlingPage, "Fling Murderer", false, function(v)
    FlingMurdererActive = v
    if v then
        task.spawn(function()
            while FlingMurdererActive do
                if Murderer and Murderer ~= LocalPlayer.Name then
                    local target = Players:FindFirstChild(Murderer)
                    if target and target.Character then SkidFling(target) end
                end
                task.wait(0.3)
            end
        end)
    end
end)

CreateToggle(FlingPage, "Fling Sheriff", false, function(v)
    FlingSheriffActive = v
    if v then
        task.spawn(function()
            while FlingSheriffActive do
                if Sheriff and Sheriff ~= LocalPlayer.Name then
                    local target = Players:FindFirstChild(Sheriff)
                    if target and target.Character then SkidFling(target) end
                end
                task.wait(0.3)
            end
        end)
    end
end)

local FlingStatus = CreateLabel(FlingPage, "0 joueur(s) sélectionné(s)")

local PlayerListFrame = Instance.new("Frame")
PlayerListFrame.Size = UDim2.new(1, 0, 0, 150)
PlayerListFrame.BackgroundColor3 = Color3.fromRGB(24, 26, 36)
PlayerListFrame.BorderSizePixel = 0
PlayerListFrame.Parent = FlingPage
Corner(PlayerListFrame, 10)

local PlayerScroll = Instance.new("ScrollingFrame")
PlayerScroll.Size = UDim2.new(1, -10, 1, -10)
PlayerScroll.Position = UDim2.new(0, 5, 0, 5)
PlayerScroll.BackgroundTransparency = 1
PlayerScroll.BorderSizePixel = 0
PlayerScroll.ScrollBarThickness = 3
PlayerScroll.ScrollBarImageColor3 = Color3.fromRGB(90, 100, 140)
PlayerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
PlayerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
PlayerScroll.Parent = PlayerListFrame

local PlayerListLayout = Instance.new("UIListLayout")
PlayerListLayout.Padding = UDim.new(0, 6)
PlayerListLayout.Parent = PlayerScroll

local function UpdateFlingStatus()
    local count = 0
    for _ in pairs(SelectedTargets) do count = count + 1 end
    FlingStatus.Text = FlingActive and ("Fling en cours (" .. count .. ")") or (count .. " joueur(s) sélectionné(s)")
    FlingStatus.TextColor3 = FlingActive and Color3.fromRGB(255, 120, 120) or Color3.fromRGB(150, 155, 185)
end

local function RefreshPlayerList()
    for _, child in pairs(PlayerScroll:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end

    local list = Players:GetPlayers()
    table.sort(list, function(a, b) return a.Name:lower() < b.Name:lower() end)

    for _, player in ipairs(list) do
        if player ~= LocalPlayer then
            local entry = Instance.new("Frame")
            entry.Size = UDim2.new(1, -4, 0, 34)
            entry.BackgroundColor3 = Color3.fromRGB(34, 36, 48)
            entry.BorderSizePixel = 0
            entry.Parent = PlayerScroll
            Corner(entry, 8)

            local check = Instance.new("TextButton")
            check.Size = UDim2.new(0, 26, 0, 26)
            check.Position = UDim2.new(0, 6, 0.5, -13)
            check.BackgroundColor3 = SelectedTargets[player.Name] and Color3.fromRGB(76, 217, 123) or Color3.fromRGB(58, 60, 75)
            check.Text = SelectedTargets[player.Name] and "✓" or ""
            check.TextColor3 = Color3.fromRGB(255,255,255)
            check.Font = Enum.Font.GothamBold
            check.TextSize = 14
            check.Parent = entry
            Corner(check, 7)

            local nameLabel = Instance.new("TextLabel")
            nameLabel.Size = UDim2.new(1, -42, 1, 0)
            nameLabel.Position = UDim2.new(0, 38, 0, 0)
            nameLabel.BackgroundTransparency = 1
            nameLabel.Text = player.DisplayName .. " (@" .. player.Name .. ")"
            nameLabel.TextColor3 = Color3.fromRGB(225, 228, 245)
            nameLabel.Font = Enum.Font.Gotham
            nameLabel.TextSize = 12
            nameLabel.TextXAlignment = Enum.TextXAlignment.Left
            nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
            nameLabel.Parent = entry

            check.MouseButton1Click:Connect(function()
                if SelectedTargets[player.Name] then
                    SelectedTargets[player.Name] = nil
                    check.BackgroundColor3 = Color3.fromRGB(58, 60, 75)
                    check.Text = ""
                else
                    SelectedTargets[player.Name] = player
                    check.BackgroundColor3 = Color3.fromRGB(76, 217, 123)
                    check.Text = "✓"
                end
                UpdateFlingStatus()
            end)
        end
    end
end

CreateButton(FlingPage, "Refresh Player List", function()
    RefreshPlayerList()
    UpdateFlingStatus()
end)

CreateButton(FlingPage, "START FLING TARGET", function()
    if FlingActive then return end
    local count = 0
    for _ in pairs(SelectedTargets) do count = count + 1 end
    if count == 0 then Notify("Aucun joueur sélectionné") return end
    FlingActive = true
    UpdateFlingStatus()
    Notify("Fling démarré (" .. count .. ")")
    task.spawn(function()
        while FlingActive do
            for name, player in pairs(SelectedTargets) do
                if not FlingActive then break end
                if player and player.Parent then
                    SkidFling(player)
                    task.wait(0.15)
                else
                    SelectedTargets[name] = nil
                end
            end
            UpdateFlingStatus()
            task.wait(0.4)
        end
    end)
end, Color3.fromRGB(70, 45, 50))

CreateButton(FlingPage, "STOP FLING TARGET", function()
    FlingActive = false
    UpdateFlingStatus()
    Notify("Fling arrêté")
end)

--======== SETTING PAGE ========--
CreateButton(SettingPage, "Laisser un avis", function()
    local ok, err = pcall(function()
        loadstring(game:HttpGet("https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/avis.lua"))()
    end)
    if not ok then
        Notify("Erreur: impossible d'ouvrir l'avis")
        warn("Avis load error:", err)
    end
end)

-- Role updater
task.spawn(function()
    while task.wait(0.2) do
        pcall(function()
            Murderer = Fetch("Knife")
            Sheriff = Fetch("Gun")
            local remote = ReplicatedStorage:FindFirstChild("GetPlayerData", true)
            if remote then roles = remote:InvokeServer() end
        end)
    end
end)

Players.PlayerAdded:Connect(function()
    task.wait(0.5)
    RefreshPlayerList()
end)
Players.PlayerRemoving:Connect(function(player)
    SelectedTargets[player.Name] = nil
    RefreshPlayerList()
    UpdateFlingStatus()
end)

RefreshPlayerList()
UpdateFlingStatus()
UpdateSilentAimButton()

-- PC toggle key (conservé)
UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.LeftControl then
        Main.Visible = not Main.Visible
    end
end)

Notify("The cat factory mobile prêt • MENU = ouvrir/fermer")
