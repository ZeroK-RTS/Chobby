--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
	return {
		name      = "Battle Login Rejoin",
		desc      = "Handles battle rejoin popup.",
		author    = "GoogleFrog",
		date      = "8 March 2017",
		license   = "GNU LGPL, v2.1 or later",
		layer     = 0,
		enabled   = true  --  loaded by default?
	}
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- The battle whose game this client is loading or playing.
local currentGameBattleID

local function DelayedInitialize()
	local lobby = WG.LibLobby.lobby

	local function OnBattleAboutToStart(listener, battleType, isSpectator)
		-- Rejoin is only offered to players, and a player starts from inside the room.
		currentGameBattleID = (not isSpectator) and lobby:GetMyBattleID() or nil
	end

	local function OnBattleAboutToStartSingleplayer()
		currentGameBattleID = nil
	end

	local function OnRejoinOption(listener, battleID)
		if battleID == currentGameBattleID then
			-- The lobby reconnected during this game, there is nothing to rejoin.
			return
		end

		local function RejoinBattleFunc()
			lobby:RejoinBattle(battleID)
		end

		WG.Chobby.ConfirmationPopup(RejoinBattleFunc, "You are still in a game. Rejoin or abandon the other players?", nil, 315, 200, "rejoin", "abandon")
	end

	lobby:AddListener("OnRejoinOption", OnRejoinOption)
	lobby:AddListener("OnBattleAboutToStart", OnBattleAboutToStart)
	WG.LibLobby.localLobby:AddListener("OnBattleAboutToStart", OnBattleAboutToStartSingleplayer)
end

function widget:ActivateMenu()
	currentGameBattleID = nil
end

function widget:Initialize()
	CHOBBY_DIR = LUA_DIRNAME .. "widgets/chobby/"
	VFS.Include(LUA_DIRNAME .. "widgets/chobby/headers/exports.lua", nil, VFS.RAW_FIRST)
	WG.Delay(DelayedInitialize, 1)
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
