local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local LocalPlayer = Players.LocalPlayer

local trigger = "kick" -- mot déclencheur (insensible à la casse)

local function check(player, message)
	if not player or player == LocalPlayer then return end -- ignore tes propres messages
	if string.find(string.lower(message), string.lower(trigger), 1, true) then
		LocalPlayer:Kick('Déclenché par ' .. player.Name .. ' : "' .. message .. '"')
	end
end

if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
	-- Nouveau système de chat
	TextChatService.MessageReceived:Connect(function(msg)
		local source = msg.TextSource
		if not source then return end
		local player = Players:GetPlayerByUserId(source.UserId)
		check(player, msg.Text or "")
	end)
else
	-- Ancien système (LegacyChatService)
	for _, player in ipairs(Players:GetPlayers()) do
		player.Chatted:Connect(function(text)
			check(player, text)
		end)
	end
	Players.PlayerAdded:Connect(function(player)
		player.Chatted:Connect(function(text)
			check(player, text)
		end)
	end)
end
