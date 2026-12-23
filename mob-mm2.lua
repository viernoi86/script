--// Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local GuiService = game:GetService("GuiService")

local LocalPlayer = Players.LocalPlayer

--// Variables
local Murderer, Sheriff = nil, nil
local roles = {}
local highlightedPlayers = {}
local currentTween = nil
local Connections = {}
local shootConnection = nil
local hasResetThisBag = false
local hasLobbyTpThisBag = false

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
    UndergroundFarm = false,
    AutoGrab = false,
    DodgeKnife = false,
    Chams = false,
    GunCham = false,
    NameESP = false,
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
    AntiAFK = false
}

-- Mettre à true pour réactiver la limite Elite (non-elite = 40, elite = 50)
local ENFORCE_ELITE_LIMIT = false

-- ====================== CONFIG / AUTO REJOIN / REEXEC ======================
local LOADER_URL = "https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/viernoi86mm2.lua"
local CONFIG_ROOT = "TheCatFactory"
local CONFIG_DIR = CONFIG_ROOT .. "/configs"
local SETTINGS_FILE = CONFIG_ROOT .. "/settings.json"

local ScriptSettings = {
    AutoLoadConfig = "",
    AutoRejoin = false,
    AutoReexecute = false,
}

local Controls = { Toggles = {}, Sliders = {} }
local SelectedConfigName = ""
local ConfigStatusLabel = nil
local ConfigListFrame = nil
local ConfigNameBox = nil

local function Notify(text)
    game:GetService("StarterGui"):SetCore("SendNotification", {
        Title = "The cat factory",
        Text = tostring(text),
        Duration = 3
    })
end

local function CanFS()
    return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
end

local function EnsureConfigDir()
    if not CanFS() then return false end
    pcall(function()
        if type(makefolder) == "function" then
            if type(isfolder) == "function" then
                if not isfolder(CONFIG_ROOT) then makefolder(CONFIG_ROOT) end
                if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
            else
                pcall(makefolder, CONFIG_ROOT)
                pcall(makefolder, CONFIG_DIR)
            end
        end
    end)
    return true
end

local function SanitizeName(name)
    name = tostring(name or "")
    name = name:gsub("[^%w%-%_ ]", "")
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if #name > 40 then name = name:sub(1, 40) end
    return name
end

local function ConfigPath(name)
    return CONFIG_DIR .. "/" .. SanitizeName(name) .. ".json"
end

local function GetLoaderCode()
    return 'loadstring(game:HttpGet("' .. LOADER_URL .. '"))()'
end

local _reexecQueuedThisSession = false

local function QueueReexecute()
    if _reexecQueuedThisSession then return true end
    local q = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
    if type(q) ~= "function" then return false end
    local ok, err = pcall(q, GetLoaderCode())
    if not ok then
        warn("QueueReexecute error:", err)
        return false
    end
    _reexecQueuedThisSession = true
    return ok
end

local function QueueReexecuteIfNeeded()
    if ScriptSettings.AutoReexecute then
        return QueueReexecute()
    end
    return false
end

local function SaveSettings()
    if not CanFS() then return false, "Filesystem non supporté" end
    EnsureConfigDir()
    local payload = {
        AutoLoadConfig = ScriptSettings.AutoLoadConfig or "",
        AutoRejoin = ScriptSettings.AutoRejoin and true or false,
        AutoReexecute = ScriptSettings.AutoReexecute and true or false,
    }
    local ok, err = pcall(function()
        writefile(SETTINGS_FILE, HttpService:JSONEncode(payload))
    end)
    return ok, err
end

local function LoadSettings()
    if not CanFS() or type(isfile) ~= "function" or not isfile(SETTINGS_FILE) then return end
    local ok, data = pcall(function()
        return HttpService:JSONDecode(readfile(SETTINGS_FILE))
    end)
    if ok and type(data) == "table" then
        if type(data.AutoLoadConfig) == "string" then ScriptSettings.AutoLoadConfig = data.AutoLoadConfig end
        if data.AutoRejoin ~= nil then ScriptSettings.AutoRejoin = data.AutoRejoin and true or false end
        if data.AutoReexecute ~= nil then ScriptSettings.AutoReexecute = data.AutoReexecute and true or false end
    end
end

local function GetConfigPayload()
    return {
        Config = Config,
        FlySpeed = FlySpeed,
        EnforceEliteLimit = ENFORCE_ELITE_LIMIT,
    }
end

local function SaveConfig(name)
    name = SanitizeName(name)
    if name == "" then return false, "Nom invalide" end
    if not CanFS() then return false, "Filesystem non supporté" end
    EnsureConfigDir()
    local ok, err = pcall(function()
        writefile(ConfigPath(name), HttpService:JSONEncode(GetConfigPayload()))
    end)
    if ok then SelectedConfigName = name end
    return ok, err
end

local function ListConfigs()
    local out = {}
    if type(listfiles) ~= "function" then return out end
    EnsureConfigDir()
    local ok, files = pcall(listfiles, CONFIG_DIR)
    if not ok or type(files) ~= "table" then return out end
    for _, f in ipairs(files) do
        local name = tostring(f):match("([^/\\]+)%.json$")
        if name and name ~= "" then
            table.insert(out, name)
        end
    end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end

local function DeleteConfig(name)
    name = SanitizeName(name)
    if name == "" then return false, "Nom invalide" end
    if not CanFS() then return false, "Filesystem non supporté" end
    local path = ConfigPath(name)
    if type(isfile) ~= "function" or not isfile(path) then return false, "Config introuvable" end
    local ok, err = pcall(function()
        if type(delfile) == "function" then
            delfile(path)
        else
            error("delfile non supporté")
        end
    end)
    if ok then
        if SelectedConfigName == name then SelectedConfigName = "" end
        if ScriptSettings.AutoLoadConfig == name then
            ScriptSettings.AutoLoadConfig = ""
            SaveSettings()
        end
    end
    return ok, err
end

local function UpdateConfigStatus()
    if not ConfigStatusLabel then return end
    local selected = (SelectedConfigName ~= "" and SelectedConfigName) or "(aucune)"
    local autoload = (ScriptSettings.AutoLoadConfig ~= "" and ScriptSettings.AutoLoadConfig) or "(aucune)"
    ConfigStatusLabel.Text = "Sélectionnée: " .. selected .. "\nAutoLoad: " .. autoload
end

local function RefreshConfigList()
    if not ConfigListFrame then return end
    for _, child in ipairs(ConfigListFrame:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end

    local configs = ListConfigs()
    local y = 0
    for _, name in ipairs(configs) do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -6, 0, 30)
        btn.Position = UDim2.new(0, 3, 0, y)
        btn.BackgroundColor3 = (SelectedConfigName == name) and Color3.fromRGB(70, 90, 200) or Color3.fromRGB(40, 40, 52)
        btn.Text = name
        btn.TextColor3 = Color3.fromRGB(230, 230, 245)
        btn.Font = Enum.Font.Gotham
        btn.TextSize = 12
        btn.TextXAlignment = Enum.TextXAlignment.Left
        btn.Parent = ConfigListFrame
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

        local pad = Instance.new("UIPadding", btn)
        pad.PaddingLeft = UDim.new(0, 8)

        btn.MouseButton1Click:Connect(function()
            SelectedConfigName = name
            if ConfigNameBox then ConfigNameBox.Text = name end
            RefreshConfigList()
            UpdateConfigStatus()
        end)

        y = y + 34
    end

    ConfigListFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(y + 4, 0))
    UpdateConfigStatus()
end

local function ApplyConfig(data)
    if type(data) ~= "table" then return false, "Config invalide" end
    local cfg = data.Config
    if type(cfg) ~= "table" then cfg = {} end

    if data.EnforceEliteLimit ~= nil then
        ENFORCE_ELITE_LIMIT = data.EnforceEliteLimit and true or false
    end

    if data.FlySpeed ~= nil then
        FlySpeed = tonumber(data.FlySpeed) or FlySpeed
        if Controls.Sliders.FlySpeed then Controls.Sliders.FlySpeed.Set(FlySpeed, false) end
    end

    if cfg.AuraDistance ~= nil and Controls.Sliders.AuraDistance then
        local v = tonumber(cfg.AuraDistance) or Config.AuraDistance
        Controls.Sliders.AuraDistance.Set(v, false)
        Config.AuraDistance = v
    end

    if cfg.WalkSpeedValue ~= nil and Controls.Sliders.WalkSpeedValue then
        local v = tonumber(cfg.WalkSpeedValue) or Config.WalkSpeedValue
        Controls.Sliders.WalkSpeedValue.Set(v, false)
        Config.WalkSpeedValue = v
    end

    if cfg.FarmMode ~= nil and Controls.Toggles.FarmModeNearest then
        Controls.Toggles.FarmModeNearest.Set(cfg.FarmMode == "Nearest", true)
    end

    local boolKeys = {
        "AutoFarm","UndergroundFarm","AutoGrab","DodgeKnife","KillAura","KillAll","SilentAim","AutoShoot",
        "BlatantKill","Fly","WalkSpeed","Noclip","AntiFling","AntiAFK","Chams","GunCham",
        "NameESP","AutoReset"
    }
    for _, k in ipairs(boolKeys) do
        if cfg[k] ~= nil and Controls.Toggles[k] then
            Controls.Toggles[k].Set(cfg[k] and true or false, true)
        end
    end

    return true
end

local function LoadConfig(name)
    name = SanitizeName(name)
    if name == "" then return false, "Nom invalide" end
    if not CanFS() then return false, "Filesystem non supporté" end
    local path = ConfigPath(name)
    if type(isfile) ~= "function" or not isfile(path) then return false, "Config introuvable" end

    local ok, data = pcall(function()
        return HttpService:JSONDecode(readfile(path))
    end)
    if not ok or type(data) ~= "table" then return false, "Config invalide" end

    local applied, err = ApplyConfig(data)
    if applied then
        SelectedConfigName = name
    end
    return applied, err
end

local function DoRejoin()
    if ScriptSettings.AutoReexecute then QueueReexecute() end
    local placeId = game.PlaceId
    local jobId = game.JobId
    local ok = pcall(function()
        if #Players:GetPlayers() <= 1 then
            TeleportService:Teleport(placeId, LocalPlayer)
        else
            TeleportService:TeleportToPlaceInstance(placeId, jobId, LocalPlayer)
        end
    end)
    if not ok then
        pcall(function()
            TeleportService:Teleport(placeId, LocalPlayer)
        end)
    end
end

local function ServerHop()
    Notify("Recherche d'un serveur...")
    if ScriptSettings.AutoReexecute then QueueReexecute() end

    local placeId = game.PlaceId
    local currentJobId = game.JobId
    local cursor = ""
    local attempts = 0

    while attempts < 5 do
        attempts = attempts + 1
        local url = "https://games.roblox.com/v1/games/" .. placeId .. "/servers/Public?sortOrder=Asc&limit=100"
        if cursor ~= "" then
            url = url .. "&cursor=" .. HttpService:UrlEncode(cursor)
        end

        local ok, data = pcall(function()
            return HttpService:JSONDecode(game:HttpGet(url))
        end)

        if ok and type(data) == "table" and type(data.data) == "table" then
            local candidates = {}
            for _, server in ipairs(data.data) do
                local id = server and server.id
                local playing = tonumber(server and server.playing) or 0
                local maxPlayers = tonumber(server and server.maxPlayers) or 0
                if id and id ~= currentJobId and playing < maxPlayers then
                    table.insert(candidates, id)
                end
            end

            if #candidates > 0 then
                local target = candidates[math.random(1, #candidates)]
                local tpOk, tpErr = pcall(function()
                    TeleportService:TeleportToPlaceInstance(placeId, target, LocalPlayer)
                end)
                if tpOk then
                    Notify("Server hop...")
                    return true
                else
                    warn("ServerHop teleport error:", tpErr)
                end
            end

            cursor = data.nextPageCursor or ""
            if cursor == "" then break end
        else
            break
        end
    end

    local fallbackOk = pcall(function()
        TeleportService:Teleport(placeId, LocalPlayer)
    end)
    if fallbackOk then
        Notify("Server hop (fallback)...")
        return true
    end

    Notify("Server hop impossible")
    return false
end

-- Auto rejoin on error/prompt
pcall(function()
    GuiService.ErrorMessageChanged:Connect(function()
        if not ScriptSettings.AutoRejoin then return end
        task.wait(1.5)
        DoRejoin()
    end)
end)

pcall(function()
    TeleportService.TeleportInitFailed:Connect(function(player)
        if player ~= LocalPlayer then return end
        if not ScriptSettings.AutoRejoin then return end
        task.wait(1.5)
        DoRejoin()
    end)
end)

-- ====================== FIN CONFIG / AUTO REJOIN / REEXEC ======================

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
    local yOffset = Config.UndergroundFarm and -3 or AF.Height -- -3 = sous la carte (underground)
    local targetPos = pos + Vector3.new(0, yOffset, 0)
    local targetCFrame = CFrame.new(targetPos)
    local distance = (AF.HRP.Position - targetPos).Magnitude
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

local function AF_TeleportToLobby()
    for _, folder in pairs(workspace:GetChildren()) do
        if string.find(string.lower(folder.Name), "lobby") then
            for _, obj in pairs(folder:GetDescendants()) do
                if obj:IsA("SpawnLocation") then
                    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                    if hrp then
                        if AF.CurrentTween then AF.CurrentTween:Cancel() AF.CurrentTween = nil end
                        AF_RemoveBodyVelocity()
                        hrp.CFrame = CFrame.new(obj.Position + Vector3.new(0, 5, 0))
                        return true
                    end
                end
            end
        end
    end
    return false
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
                -- Gestion Auto Reset / TP Lobby (bag full)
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
                        if Config.AutoReset then
                            if not hasResetThisBag then
                                hasResetThisBag = true
                                AF.Humanoid.Health = 0
                            end
                        else
                            if not hasLobbyTpThisBag then
                                hasLobbyTpThisBag = true
                                AF_TeleportToLobby()
                            end
                        end
                        task.wait(0.4)
                    else
                        hasResetThisBag = false
                        hasLobbyTpThisBag = false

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
    local time = math.clamp(dist / speed, 0.15, 3.8)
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

-- Name ESP
local function createUsernameTag(player)
    if player == LocalPlayer then return end
    local character = player.Character
    if character and character:FindFirstChild("Head") then
        local head = character.Head
        if not head:FindFirstChild("UsernameTag") then
            local billboard = Instance.new("BillboardGui")
            billboard.Name = "UsernameTag"
            billboard.Adornee = head
            billboard.Parent = head
            billboard.Size = UDim2.new(0, 200, 0, 50)
            billboard.StudsOffset = Vector3.new(0, 2.5, 0)
            billboard.AlwaysOnTop = true

            local textLabel = Instance.new("TextLabel")
            textLabel.Parent = billboard
            textLabel.Text = player.DisplayName .. "\n@" .. player.Name
            textLabel.TextSize = 14
            textLabel.BackgroundTransparency = 1
            textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
            textLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            textLabel.TextStrokeTransparency = 0.4
            textLabel.Size = UDim2.new(1, 0, 1, 0)
            textLabel.Font = Enum.Font.GothamBold
            textLabel.TextYAlignment = Enum.TextYAlignment.Center
        end
    end
end

local function DestroyNameESP()
    for _, player in pairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild("Head") then
            local tag = player.Character.Head:FindFirstChild("UsernameTag")
            if tag then tag:Destroy() end
        end
    end
end

--==================== UI (MOBILE) ====================--
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "The cat factory"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = game:GetService("CoreGui")

local function MakeDraggable(handle, target)
    local dragging = false
    local dragStart = nil
    local startPos = nil

    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = target.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)

    handle.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            target.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end)
end

-- Floating MENU button (mobile)
local MenuBtn = Instance.new("TextButton")
MenuBtn.Name = "MenuButton"
MenuBtn.Size = UDim2.new(0, 62, 0, 62)
MenuBtn.Position = UDim2.new(0, 14, 0.5, 60)
MenuBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
MenuBtn.Text = "MENU"
MenuBtn.TextColor3 = Color3.fromRGB(235, 235, 255)
MenuBtn.Font = Enum.Font.GothamBold
MenuBtn.TextSize = 14
MenuBtn.AutoButtonColor = true
MenuBtn.Parent = ScreenGui
Instance.new("UICorner", MenuBtn).CornerRadius = UDim.new(1, 0)
local menuStroke = Instance.new("UIStroke", MenuBtn)
menuStroke.Color = Color3.fromRGB(90, 110, 220)
menuStroke.Thickness = 1.5

-- Floating AIM button (mobile)
local AimBtn = Instance.new("TextButton")
AimBtn.Name = "AimButton"
AimBtn.Size = UDim2.new(0, 62, 0, 62)
AimBtn.Position = UDim2.new(0, 14, 0.5, -10)
AimBtn.BackgroundColor3 = Color3.fromRGB(45, 28, 28)
AimBtn.Text = "AIM"
AimBtn.TextColor3 = Color3.fromRGB(255, 220, 220)
AimBtn.Font = Enum.Font.GothamBold
AimBtn.TextSize = 14
AimBtn.AutoButtonColor = true
AimBtn.Parent = ScreenGui
Instance.new("UICorner", AimBtn).CornerRadius = UDim.new(1, 0)
local aimStroke = Instance.new("UIStroke", AimBtn)
aimStroke.Color = Color3.fromRGB(220, 90, 90)
aimStroke.Thickness = 1.5

MakeDraggable(MenuBtn, MenuBtn)
MakeDraggable(AimBtn, AimBtn)

local Main = Instance.new("Frame")
Main.Size = UDim2.new(0, 360, 0, 500)
Main.Position = UDim2.new(0.5, -180, 0.5, -250)
Main.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
Main.BorderSizePixel = 0
Main.Active = true
Main.Visible = true
Main.Parent = ScreenGui

local uiScale = Instance.new("UIScale")
uiScale.Parent = Main
do
    local cam = workspace.CurrentCamera
    if cam then
        local vp = cam.ViewportSize
        local s = math.clamp(math.min(vp.X / 430, vp.Y / 560), 0.7, 1)
        uiScale.Scale = s
        cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            local v = cam.ViewportSize
            uiScale.Scale = math.clamp(math.min(v.X / 430, v.Y / 560), 0.7, 1)
        end)
    end
end

Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 12)
local stroke = Instance.new("UIStroke", Main)
stroke.Color = Color3.fromRGB(40, 40, 55)
stroke.Thickness = 1.2

-- Title
local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 42)
TitleBar.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
TitleBar.BorderSizePixel = 0
TitleBar.Parent = Main
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 12)

local TitleFix = Instance.new("Frame")
TitleFix.Size = UDim2.new(1, 0, 0, 12)
TitleFix.Position = UDim2.new(0, 0, 1, -12)
TitleFix.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
TitleFix.BorderSizePixel = 0
TitleFix.Parent = TitleBar

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -50, 1, 0)
Title.Position = UDim2.new(0, 14, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "The cat factory"
Title.TextColor3 = Color3.fromRGB(235, 235, 255)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 16
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = TitleBar

local Close = Instance.new("TextButton")
Close.Size = UDim2.new(0, 32, 0, 32)
Close.Position = UDim2.new(1, -38, 0.5, -16)
Close.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
Close.Text = "✕"
Close.TextColor3 = Color3.fromRGB(255, 90, 90)
Close.Font = Enum.Font.GothamBold
Close.TextSize = 14
Close.Parent = TitleBar
Instance.new("UICorner", Close).CornerRadius = UDim.new(0, 8)

MakeDraggable(TitleBar, Main)

Close.MouseButton1Click:Connect(function()
    Main.Visible = false -- Mobile: X cache le menu (ne détruit pas)
end)

MenuBtn.MouseButton1Click:Connect(function()
    Main.Visible = not Main.Visible
end)

AimBtn.MouseButton1Click:Connect(function()
    if Sheriff == LocalPlayer.Name and Murderer then
        Equip("Gun")
        ShootMurderer(false)
    elseif Murderer then
        Notify("Tu n'es pas Sheriff")
    else
        Notify("Pas de Murderer")
    end
end)

-- ========== USER PROFILE ==========
local UserProfile = Instance.new("Frame")
UserProfile.Size = UDim2.new(1, -16, 0, 52)
UserProfile.Position = UDim2.new(0, 8, 0, 48)
UserProfile.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
UserProfile.BorderSizePixel = 0
UserProfile.Parent = Main
Instance.new("UICorner", UserProfile).CornerRadius = UDim.new(0, 10)

local Avatar = Instance.new("ImageLabel")
Avatar.Size = UDim2.new(0, 38, 0, 38)
Avatar.Position = UDim2.new(0, 8, 0.5, -19)
Avatar.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
Avatar.BorderSizePixel = 0
Avatar.Parent = UserProfile
Instance.new("UICorner", Avatar).CornerRadius = UDim.new(1, 0)

local successThumb, contentThumb = pcall(function()
    return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
end)
if successThumb then
    Avatar.Image = contentThumb
else
    Avatar.Image = "rbxassetid://0"
end

local DisplayNameLabel = Instance.new("TextLabel")
DisplayNameLabel.Size = UDim2.new(1, -60, 0, 20)
DisplayNameLabel.Position = UDim2.new(0, 54, 0, 7)
DisplayNameLabel.BackgroundTransparency = 1
DisplayNameLabel.Text = LocalPlayer.DisplayName
DisplayNameLabel.TextColor3 = Color3.fromRGB(240, 240, 255)
DisplayNameLabel.Font = Enum.Font.GothamBold
DisplayNameLabel.TextSize = 14
DisplayNameLabel.TextXAlignment = Enum.TextXAlignment.Left
DisplayNameLabel.Parent = UserProfile

local UsernameLabel = Instance.new("TextLabel")
UsernameLabel.Size = UDim2.new(1, -60, 0, 18)
UsernameLabel.Position = UDim2.new(0, 54, 0, 27)
UsernameLabel.BackgroundTransparency = 1
UsernameLabel.Text = "@" .. LocalPlayer.Name
UsernameLabel.TextColor3 = Color3.fromRGB(140, 140, 170)
UsernameLabel.Font = Enum.Font.Gotham
UsernameLabel.TextSize = 12
UsernameLabel.TextXAlignment = Enum.TextXAlignment.Left
UsernameLabel.Parent = UserProfile

-- Tabs
local TabBar = Instance.new("ScrollingFrame")
TabBar.Size = UDim2.new(1, -16, 0, 36)
TabBar.Position = UDim2.new(0, 8, 0, 106)
TabBar.BackgroundTransparency = 1
TabBar.BorderSizePixel = 0
TabBar.ScrollBarThickness = 2
TabBar.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 120)
TabBar.CanvasSize = UDim2.new(0, 0, 0, 0)
TabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
TabBar.ScrollingDirection = Enum.ScrollingDirection.X
TabBar.Parent = Main

local TabLayout = Instance.new("UIListLayout")
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.Padding = UDim.new(0, 6)
TabLayout.Parent = TabBar

local Pages = {}
local CurrentPage = nil

local function CreateTab(name)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 58, 1, -4)
    btn.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(180, 180, 200)
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 12
    btn.Parent = TabBar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, -16, 1, -154)
    page.Position = UDim2.new(0, 8, 0, 148)
    page.BackgroundTransparency = 1
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = Color3.fromRGB(70, 70, 90)
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    page.Parent = Main

    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 8)
    list.Parent = page

    Pages[name] = {Button = btn, Page = page}

    btn.MouseButton1Click:Connect(function()
        if CurrentPage then
            Pages[CurrentPage].Page.Visible = false
            Pages[CurrentPage].Button.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
            Pages[CurrentPage].Button.TextColor3 = Color3.fromRGB(180, 180, 200)
        end
        CurrentPage = name
        page.Visible = true
        btn.BackgroundColor3 = Color3.fromRGB(70, 90, 200)
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    end)

    return page
end

local function CreateToggle(parent, name, default, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 38)
    frame.BackgroundColor3 = Color3.fromRGB(26, 26, 34)
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -65, 1, 0)
    label.Position = UDim2.new(0, 12, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = name
    label.TextColor3 = Color3.fromRGB(220, 220, 235)
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextWrapped = true
    label.Parent = frame

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 48, 0, 26)
    btn.Position = UDim2.new(1, -56, 0.5, -13)
    btn.BackgroundColor3 = default and Color3.fromRGB(90, 200, 130) or Color3.fromRGB(50, 50, 60)
    btn.Text = ""
    btn.Parent = frame
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 13)

    local state = default and true or false
    local function setVisual(v)
        state = v and true or false
        btn.BackgroundColor3 = state and Color3.fromRGB(90, 200, 130) or Color3.fromRGB(50, 50, 60)
    end

    btn.MouseButton1Click:Connect(function()
        setVisual(not state)
        callback(state)
    end)

    return {
        Set = function(v, fireCallback)
            setVisual(v)
            if fireCallback then callback(state) end
        end,
        Get = function()
            return state
        end
    }
end

local function CreateButton(parent, name, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 38)
    btn.BackgroundColor3 = Color3.fromRGB(32, 32, 44)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(220, 220, 240)
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 13
    btn.Parent = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    btn.MouseButton1Click:Connect(callback)
    return btn
end

local function CreateSlider(parent, name, min, max, default, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 56)
    frame.BackgroundColor3 = Color3.fromRGB(26, 26, 34)
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 0, 20)
    label.Position = UDim2.new(0, 12, 0, 6)
    label.BackgroundTransparency = 1
    label.Text = name .. ": " .. tostring(default)
    label.TextColor3 = Color3.fromRGB(220, 220, 235)
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = frame

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, -24, 0, 8)
    bar.Position = UDim2.new(0, 12, 0, 36)
    bar.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
    bar.Parent = frame
    Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 4)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default - min) / math.max(max - min, 1), 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(100, 140, 255)
    fill.Parent = bar
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

    local dragging = false

    local function setValue(value, fireCallback)
        value = math.floor(tonumber(value) or default)
        value = math.clamp(value, min, max)
        local rel = (value - min) / math.max(max - min, 1)
        fill.Size = UDim2.new(rel, 0, 1, 0)
        label.Text = name .. ": " .. tostring(value)
        if fireCallback then callback(value) end
        return value
    end

    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local rel = math.clamp((input.Position.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
            local value = math.floor(min + (max - min) * rel + 0.5)
            setValue(value, true)
        end
    end)

    return {
        Set = function(v, fireCallback)
            setValue(v, fireCallback)
        end
    }
end

local function CreateLabel(parent, text, sizeY)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, sizeY or 20)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.fromRGB(170, 170, 190)
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextWrapped = true
    lbl.Parent = parent
    return lbl
end

-- Create Pages
local MainPage = CreateTab("Main")
local CombatPage = CreateTab("Combat")
local MovePage = CreateTab("Move")
local VisualPage = CreateTab("Visual")
local TPPage = CreateTab("TP")
local FlingPage = CreateTab("Fling")
local SettingPage = CreateTab("Setting")

-- Open first tab
Pages["Main"].Button.BackgroundColor3 = Color3.fromRGB(70, 90, 200)
Pages["Main"].Button.TextColor3 = Color3.fromRGB(255, 255, 255)
Pages["Main"].Page.Visible = true
CurrentPage = "Main"

--======== MAIN PAGE ========--
Controls.Toggles.AutoFarm = CreateToggle(MainPage, "Auto Farm", false, function(v)
    Config.AutoFarm = v
    if v then
        StartAutoFarm()
    else
        StopAutoFarm()
    end
end)

Controls.Toggles.FarmModeNearest = CreateToggle(MainPage, "Farm Mode: Nearest", true, function(v)
    Config.FarmMode = v and "Nearest" or "Randomize"
end)

Controls.Toggles.UndergroundFarm = CreateToggle(MainPage, "Underground Farm (sous le sol)", false, function(v)
    Config.UndergroundFarm = v
end)

Controls.Toggles.AutoReset = CreateToggle(MainPage, "Auto Reset (bag full)", false, function(v)
    Config.AutoReset = v
end)

Controls.Toggles.AutoGrab = CreateToggle(MainPage, "Auto Grab Gun", false, function(v)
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

Controls.Toggles.DodgeKnife = CreateToggle(MainPage, "Dodge Knife", false, function(v)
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
Controls.Toggles.KillAura = CreateToggle(CombatPage, "Kill Aura", false, function(v)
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

Controls.Sliders.AuraDistance = CreateSlider(CombatPage, "Aura Distance", 5, 40, 15, function(v)
    Config.AuraDistance = v
end)

Controls.Toggles.KillAll = CreateToggle(CombatPage, "Auto Kill All", false, function(v)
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

Controls.Toggles.SilentAim = CreateToggle(CombatPage, "Silent Aim", false, function(v)
    Config.SilentAim = v
    if v then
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
end)

Controls.Toggles.AutoShoot = CreateToggle(CombatPage, "Auto Shoot Murderer", false, function(v)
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

Controls.Toggles.BlatantKill = CreateToggle(CombatPage, "Blatant Kill Murderer", false, function(v)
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
Controls.Toggles.Fly = CreateToggle(MovePage, "Fly", false, function(v)
    Config.Fly = v
    Flying = v
    if v then StartFly() else StopFly() end
end)

Controls.Sliders.FlySpeed = CreateSlider(MovePage, "Fly Speed", 20, 150, 50, function(v)
    FlySpeed = v
end)

Controls.Toggles.WalkSpeed = CreateToggle(MovePage, "WalkSpeed", false, function(v)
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

Controls.Sliders.WalkSpeedValue = CreateSlider(MovePage, "Walk Speed Value", 16, 50, 22, function(v)
    Config.WalkSpeedValue = v
end)

Controls.Toggles.Noclip = CreateToggle(MovePage, "Noclip", false, function(v)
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

Controls.Toggles.AntiFling = CreateToggle(MovePage, "Anti Fling", false, function(v)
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

Controls.Toggles.AntiAFK = CreateToggle(MovePage, "Anti AFK", false, function(v)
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
Controls.Toggles.Chams = CreateToggle(VisualPage, "Player Chams", false, function(v)
    Config.Chams = v
    if v then
        Connections.Chams = RunService.Heartbeat:Connect(ManageChams)
    else
        if Connections.Chams then Connections.Chams:Disconnect() Connections.Chams = nil end
        for _, hl in pairs(highlightedPlayers) do if hl then hl:Destroy() end end
        table.clear(highlightedPlayers)
    end
end)

Controls.Toggles.GunCham = CreateToggle(VisualPage, "Gun Cham", false, function(v)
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

Controls.Toggles.NameESP = CreateToggle(VisualPage, "Name ESP", false, function(v)
    Config.NameESP = v
    if v then
        Connections.NameESP = RunService.Heartbeat:Connect(function()
            for _, player in pairs(Players:GetPlayers()) do
                if player.Character then
                    createUsernameTag(player)
                end
            end
        end)
    else
        if Connections.NameESP then Connections.NameESP:Disconnect() Connections.NameESP = nil end
        DestroyNameESP()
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
    if plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
        LocalPlayer.Character.HumanoidRootPart.CFrame = plr.Character.HumanoidRootPart.CFrame
    end
end)

CreateButton(TPPage, "TP Sheriff", function()
    if not Sheriff then return Notify("Pas de Sheriff") end
    local plr = Players:FindFirstChild(Sheriff)
    if plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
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

local FlingStatus = Instance.new("TextLabel")
FlingStatus.Size = UDim2.new(1, 0, 0, 20)
FlingStatus.BackgroundTransparency = 1
FlingStatus.Text = "  0 joueur(s) sélectionné(s)"
FlingStatus.TextColor3 = Color3.fromRGB(180, 180, 200)
FlingStatus.Font = Enum.Font.Gotham
FlingStatus.TextSize = 12
FlingStatus.TextXAlignment = Enum.TextXAlignment.Left
FlingStatus.Parent = FlingPage

local PlayerListFrame = Instance.new("Frame")
PlayerListFrame.Size = UDim2.new(1, 0, 0, 150)
PlayerListFrame.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
PlayerListFrame.Parent = FlingPage
Instance.new("UICorner", PlayerListFrame).CornerRadius = UDim.new(0, 8)

local PlayerScroll = Instance.new("ScrollingFrame")
PlayerScroll.Size = UDim2.new(1, -8, 1, -8)
PlayerScroll.Position = UDim2.new(0, 4, 0, 4)
PlayerScroll.BackgroundTransparency = 1
PlayerScroll.ScrollBarThickness = 3
PlayerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
PlayerScroll.Parent = PlayerListFrame

local PlayerListLayout = Instance.new("UIListLayout")
PlayerListLayout.Padding = UDim.new(0, 4)
PlayerListLayout.Parent = PlayerScroll

local function UpdateFlingStatus()
    local count = 0
    for _ in pairs(SelectedTargets) do count = count + 1 end
    FlingStatus.Text = FlingActive and ("  Fling en cours ("..count..")") or ("  "..count.." joueur(s) sélectionné(s)")
    FlingStatus.TextColor3 = FlingActive and Color3.fromRGB(255, 110, 110) or Color3.fromRGB(180, 180, 200)
end

local function RefreshPlayerList()
    for _, child in pairs(PlayerScroll:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    local y = 0
    local list = Players:GetPlayers()
    table.sort(list, function(a,b) return a.Name:lower() < b.Name:lower() end)
    for _, player in ipairs(list) do
        if player ~= LocalPlayer then
            local entry = Instance.new("Frame")
            entry.Size = UDim2.new(1, 0, 0, 30)
            entry.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
            entry.Parent = PlayerScroll
            Instance.new("UICorner", entry).CornerRadius = UDim.new(0, 6)

            local check = Instance.new("TextButton")
            check.Size = UDim2.new(0, 24, 0, 24)
            check.Position = UDim2.new(0, 4, 0.5, -12)
            check.BackgroundColor3 = SelectedTargets[player.Name] and Color3.fromRGB(90, 200, 130) or Color3.fromRGB(55, 55, 65)
            check.Text = SelectedTargets[player.Name] and "✓" or ""
            check.TextColor3 = Color3.fromRGB(255,255,255)
            check.Font = Enum.Font.GothamBold
            check.TextSize = 13
            check.Parent = entry
            Instance.new("UICorner", check).CornerRadius = UDim.new(0, 6)

            local nameLabel = Instance.new("TextLabel")
            nameLabel.Size = UDim2.new(1, -38, 1, 0)
            nameLabel.Position = UDim2.new(0, 34, 0, 0)
            nameLabel.BackgroundTransparency = 1
            nameLabel.Text = player.DisplayName .. "  (@" .. player.Name .. ")"
            nameLabel.TextColor3 = Color3.fromRGB(220, 220, 235)
            nameLabel.Font = Enum.Font.Gotham
            nameLabel.TextSize = 12
            nameLabel.TextXAlignment = Enum.TextXAlignment.Left
            nameLabel.Parent = entry

            check.MouseButton1Click:Connect(function()
                if SelectedTargets[player.Name] then
                    SelectedTargets[player.Name] = nil
                    check.BackgroundColor3 = Color3.fromRGB(55, 55, 65)
                    check.Text = ""
                else
                    SelectedTargets[player.Name] = player
                    check.BackgroundColor3 = Color3.fromRGB(90, 200, 130)
                    check.Text = "✓"
                end
                UpdateFlingStatus()
            end)
            y = y + 34
        end
    end
    PlayerScroll.CanvasSize = UDim2.new(0, 0, 0, y + 5)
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
    Notify("Fling démarré ("..count..")")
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
end)

CreateButton(FlingPage, "STOP FLING TARGET", function()
    FlingActive = false
    UpdateFlingStatus()
    Notify("Fling arrêté")
end)

--======== SETTING PAGE ========--
CreateLabel(SettingPage, "Config (sauvegarde / chargement)", 20)

ConfigNameBox = Instance.new("TextBox")
ConfigNameBox.Size = UDim2.new(1, 0, 0, 36)
ConfigNameBox.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
ConfigNameBox.PlaceholderText = "Nom de la config..."
ConfigNameBox.Text = ""
ConfigNameBox.ClearTextOnFocus = false
ConfigNameBox.TextColor3 = Color3.fromRGB(230, 230, 245)
ConfigNameBox.PlaceholderColor3 = Color3.fromRGB(130, 130, 150)
ConfigNameBox.Font = Enum.Font.Gotham
ConfigNameBox.TextSize = 13
ConfigNameBox.TextXAlignment = Enum.TextXAlignment.Left
ConfigNameBox.Parent = SettingPage
Instance.new("UICorner", ConfigNameBox).CornerRadius = UDim.new(0, 8)
local namePad = Instance.new("UIPadding", ConfigNameBox)
namePad.PaddingLeft = UDim.new(0, 10)
namePad.PaddingRight = UDim.new(0, 10)

CreateButton(SettingPage, "Sauvegarder la config", function()
    local name = SanitizeName(ConfigNameBox.Text)
    if name == "" then Notify("Nom de config invalide") return end
    local ok, err = SaveConfig(name)
    if ok then
        Notify("Config sauvegardée: " .. name)
        RefreshConfigList()
    else
        Notify("Erreur save: " .. tostring(err))
    end
end)

CreateButton(SettingPage, "Charger la config", function()
    local name = SanitizeName(ConfigNameBox.Text ~= "" and ConfigNameBox.Text or SelectedConfigName)
    if name == "" then Notify("Sélectionne une config") return end
    local ok, err = LoadConfig(name)
    if ok then
        Notify("Config chargée: " .. name)
        RefreshConfigList()
    else
        Notify("Erreur load: " .. tostring(err))
    end
end)

CreateButton(SettingPage, "Supprimer la config", function()
    local name = SanitizeName(ConfigNameBox.Text ~= "" and ConfigNameBox.Text or SelectedConfigName)
    if name == "" then Notify("Sélectionne une config") return end
    local ok, err = DeleteConfig(name)
    if ok then
        Notify("Config supprimée: " .. name)
        if ConfigNameBox.Text == name then ConfigNameBox.Text = "" end
        RefreshConfigList()
    else
        Notify("Erreur delete: " .. tostring(err))
    end
end)

CreateButton(SettingPage, "Définir AutoLoad (config sélectionnée)", function()
    local name = SanitizeName(ConfigNameBox.Text ~= "" and ConfigNameBox.Text or SelectedConfigName)
    if name == "" then Notify("Sélectionne une config") return end
    ScriptSettings.AutoLoadConfig = name
    local ok, err = SaveSettings()
    if ok then
        Notify("AutoLoad: " .. name)
        UpdateConfigStatus()
    else
        Notify("Erreur settings: " .. tostring(err))
    end
end)

CreateButton(SettingPage, "Retirer AutoLoad", function()
    ScriptSettings.AutoLoadConfig = ""
    local ok, err = SaveSettings()
    if ok then
        Notify("AutoLoad retiré")
        UpdateConfigStatus()
    else
        Notify("Erreur settings: " .. tostring(err))
    end
end)

ConfigStatusLabel = CreateLabel(SettingPage, "Sélectionnée: (aucune)\nAutoLoad: (aucune)", 34)

local ConfigListContainer = Instance.new("Frame")
ConfigListContainer.Size = UDim2.new(1, 0, 0, 130)
ConfigListContainer.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
ConfigListContainer.BorderSizePixel = 0
ConfigListContainer.Parent = SettingPage
Instance.new("UICorner", ConfigListContainer).CornerRadius = UDim.new(0, 8)

ConfigListFrame = Instance.new("ScrollingFrame")
ConfigListFrame.Size = UDim2.new(1, -8, 1, -8)
ConfigListFrame.Position = UDim2.new(0, 4, 0, 4)
ConfigListFrame.BackgroundTransparency = 1
ConfigListFrame.BorderSizePixel = 0
ConfigListFrame.ScrollBarThickness = 3
ConfigListFrame.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 120)
ConfigListFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
ConfigListFrame.Parent = ConfigListContainer

CreateLabel(SettingPage, "Auto Rejoin / Re-execute / Server", 20)

Controls.Toggles.AutoRejoinSetting = CreateToggle(SettingPage, "Auto Rejoin (si déconnecté/erreur)", false, function(v)
    ScriptSettings.AutoRejoin = v and true or false
    local ok, err = SaveSettings()
    if not ok then
        Notify("Erreur settings: " .. tostring(err))
    end
end)

Controls.Toggles.AutoReexecuteSetting = CreateToggle(SettingPage, "Auto Re-execute (queue_on_teleport)", false, function(v)
    ScriptSettings.AutoReexecute = v and true or false
    local ok, err = SaveSettings()
    if ok then
        if ScriptSettings.AutoReexecute then
            local queued = QueueReexecute()
            if queued then
                Notify("Re-execute activé (queued)")
            else
                Notify("Re-execute activé (queue non supporté, fallback teleport)")
            end
        end
    else
        Notify("Erreur settings: " .. tostring(err))
    end
end)

CreateButton(SettingPage, "Server Hop", function()
    ServerHop()
end)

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

-- Charger settings + autoload config
LoadSettings()
if Controls.Toggles.AutoRejoinSetting then Controls.Toggles.AutoRejoinSetting.Set(ScriptSettings.AutoRejoin, false) end
if Controls.Toggles.AutoReexecuteSetting then Controls.Toggles.AutoReexecuteSetting.Set(ScriptSettings.AutoReexecute, false) end
RefreshConfigList()
UpdateConfigStatus()

if ScriptSettings.AutoReexecute then
    QueueReexecute() -- queue pour le prochain teleport/rejoin
end

if ScriptSettings.AutoLoadConfig and ScriptSettings.AutoLoadConfig ~= "" then
    local ok, err = LoadConfig(ScriptSettings.AutoLoadConfig)
    if ok then
        Notify("Config auto chargée: " .. ScriptSettings.AutoLoadConfig)
        RefreshConfigList()
        UpdateConfigStatus()
    else
        Notify("AutoLoad échoué: " .. tostring(err))
    end
end

UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.LeftControl then
        Main.Visible = not Main.Visible
    end
end)

Notify("The cat factory • MENU pour ouvrir/fermer")
