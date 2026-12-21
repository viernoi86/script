---loadingscreen---
loadstring(game:HttpGet("https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/loading-screen.lua"))()
---kick---
loadstring(game:HttpGet("https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/kick.lua"))()


local games = {
    [142823291] = function()
loadstring(game:HttpGet("https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/loader%20mobil%20pc%20mm2"))()
        print("MM2")
    end,

[80469437126309] = function()
loadstring(game:HttpGet("https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/loader%20mobil%20pc%20mm2"))()
        print("MM2-MOBILE")
    end,    

    [286090429] = function()
    loadstring(game:HttpGet("https://raw.githubusercontent.com/viernoi86/arsenal/refs/heads/main/arsenal.lua"))()
        print("Arsenal")
    end,
    [17887390746] = function()
    loadstring(game:HttpGet("https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/Unnamed-Shooter.lua"))()
        print("Unnamed-Shooter")
    end,
    

    [147848991] = function()
    loadstring(game:HttpGet("https://raw.githubusercontent.com/viernoi86/script/refs/heads/main/be-a-parkour-ninja.lua"))()
        print("Be-A-Parkour-Ninja")
    end
}

local script = games[game.PlaceId]

if script then
    script()
else
    warn("Jeu non supporté : " .. game.PlaceId)
end
