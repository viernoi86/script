
local HttpService = game:GetService("HttpService")

local API_URL = "https://pijjrlznfpbfztmjtmce.supabase.co/functions/v1/verify-key"
local SCRIPT_URL = "https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/base.lua"

local checking = false

-- GUI
local gui = Instance.new("ScreenGui")
gui.Name = "KeySystem"
gui.ResetOnSpawn = false

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(400, 245)
frame.Position = UDim2.new(0.5, -200, 0.5, -122)
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
frame.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = frame

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(65, 75, 100)
stroke.Thickness = 1
stroke.Parent = frame

-- Titre
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -55, 0, 45)
title.Position = UDim2.fromOffset(15, 5)
title.BackgroundTransparency = 1
title.Text = "KEY SYSTEM"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.TextSize = 23
title.Font = Enum.Font.GothamBold
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = frame

-- Fermeture
local closeButton = Instance.new("TextButton")
closeButton.Size = UDim2.fromOffset(32, 32)
closeButton.Position = UDim2.new(1, -42, 0, 10)
closeButton.BackgroundColor3 = Color3.fromRGB(180, 55, 65)
closeButton.Text = "×"
closeButton.TextColor3 = Color3.new(1, 1, 1)
closeButton.TextSize = 23
closeButton.Font = Enum.Font.GothamBold
closeButton.Parent = frame

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 7)
closeCorner.Parent = closeButton

closeButton.MouseButton1Click:Connect(function()
    gui:Destroy()
end)

-- Description
local description = Instance.new("TextLabel")
description.Size = UDim2.new(1, -40, 0, 25)
description.Position = UDim2.fromOffset(20, 52)
description.BackgroundTransparency = 1
description.Text = "Entre ta clé pour accéder au script."
description.TextColor3 = Color3.fromRGB(155, 155, 170)
description.TextSize = 13
description.Font = Enum.Font.Gotham
description.TextXAlignment = Enum.TextXAlignment.Left
description.Parent = frame

-- Champ clé
local keyBox = Instance.new("TextBox")
keyBox.Size = UDim2.new(1, -40, 0, 43)
keyBox.Position = UDim2.fromOffset(20, 88)
keyBox.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
keyBox.PlaceholderText = "RBX-XXXX-XXXX-XXXX"
keyBox.Text = ""
keyBox.TextColor3 = Color3.new(1, 1, 1)
keyBox.PlaceholderColor3 = Color3.fromRGB(120, 120, 130)
keyBox.TextSize = 14
keyBox.Font = Enum.Font.Gotham
keyBox.ClearTextOnFocus = false
keyBox.Parent = frame

local inputCorner = Instance.new("UICorner")
inputCorner.CornerRadius = UDim.new(0, 8)
inputCorner.Parent = keyBox

-- Bouton
local verifyButton = Instance.new("TextButton")
verifyButton.Size = UDim2.new(1, -40, 0, 42)
verifyButton.Position = UDim2.fromOffset(20, 143)
verifyButton.BackgroundColor3 = Color3.fromRGB(65, 115, 245)
verifyButton.Text = "Vérifier la clé"
verifyButton.TextColor3 = Color3.new(1, 1, 1)
verifyButton.TextSize = 15
verifyButton.Font = Enum.Font.GothamBold
verifyButton.Parent = frame

local buttonCorner = Instance.new("UICorner")
buttonCorner.CornerRadius = UDim.new(0, 8)
buttonCorner.Parent = verifyButton

-- Statut
local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -40, 0, 42)
status.Position = UDim2.fromOffset(20, 193)
status.BackgroundTransparency = 1
status.Text = "En attente d'une clé..."
status.TextColor3 = Color3.fromRGB(165, 165, 180)
status.TextSize = 13
status.Font = Enum.Font.Gotham
status.TextWrapped = true
status.Parent = frame

-- Placement
if gethui then
    gui.Parent = gethui()
else
    gui.Parent = game:GetService("CoreGui")
end

local function setStatus(message, color)
    status.Text = message
    status.TextColor3 = color
end

-- Vérification API
local function verifyKey(key)

    local body = HttpService:JSONEncode({
        key = key
    })

    local success, response = pcall(function()
        return request({
            Url = API_URL,
            Method = "POST",
            Headers = {
                ["Content-Type"] = "application/json"
            },
            Body = body
        })
    end)

    if not success then
        return false, "Impossible de contacter le serveur."
    end

    if not response or not response.Body then
        return false, "Réponse du serveur invalide."
    end

    local decodeSuccess, data = pcall(function()
        return HttpService:JSONDecode(response.Body)
    end)

    if not decodeSuccess or type(data) ~= "table" then
        return false, "Réponse JSON invalide."
    end

    if response.StatusCode < 200 or response.StatusCode >= 300 then
        return false, data.error or data.message or "Erreur API."
    end

    if data.valid ~= true then
        local reasons = {
            invalid_format = "Format de clé incorrect.",
            not_found = "Clé introuvable.",
            expired = "Cette clé a expiré.",
            revoked = "Cette clé a été révoquée."
        }

        return false, reasons[data.reason] or "Clé invalide."
    end

    local expiration = data.expiresAt
    local duration = data.duration or "Inconnue"

    if expiration then
        return true, "Clé valide ! Expiration : " .. tostring(expiration)
    end

    return true, "Clé valide ! Durée : " .. tostring(duration)
end

-- Bouton de vérification
verifyButton.MouseButton1Click:Connect(function()

    if checking then
        return
    end

    local key = keyBox.Text:match("^%s*(.-)%s*$")

    if key == "" then
        setStatus("Entre une clé avant de continuer.", Color3.fromRGB(255, 180, 70))
        return
    end

    checking = true
    verifyButton.Text = "Vérification..."
    verifyButton.Active = false
    verifyButton.BackgroundColor3 = Color3.fromRGB(75, 85, 120)

    setStatus("Connexion à Supabase...", Color3.fromRGB(180, 180, 190))

    local valid, message = verifyKey(key)

   if valid then
    setStatus(message, Color3.fromRGB(80, 220, 130))
    verifyButton.Text = "Clé acceptée"

    print("[KEY SYSTEM] Clé valide !")
    print("[KEY SYSTEM] Chargement de base.lua...")

    task.wait(1)

    gui:Destroy()

    local success, err = pcall(function()
        loadstring(game:HttpGet(
            "https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/base.lua"
        ))()
    end)

    if not success then
        warn("[KEY SYSTEM] Erreur de chargement : " .. tostring(err))
    end

else
    setStatus(message, Color3.fromRGB(255, 85, 85))
    verifyButton.Text = "Réessayer"
    verifyButton.Active = true
    verifyButton.BackgroundColor3 = Color3.fromRGB(65, 115, 245)
    checking = false

    print("[KEY SYSTEM] Clé invalide : " .. message)
end
end)
