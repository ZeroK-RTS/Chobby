--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
	return {
		name      = "Notification Handler",
		desc      = "Handles notification.",
		author    = "GoogleFrog",
		date      = "23 November 2017",
		license   = "GNU LGPL, v2.1 or later",
		layer     = -100000,
		enabled   = true  --  loaded by default?
	}
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local WAITING_RING_COOLDOWN = 30 -- seconds
local POST_BATTLE_END_GRACE = 2 -- seconds, avoids racing with post-game queue rotation
local RING_SOUND = "sounds/beep4.wav"
local RING_POPUP_TIME = 15

local trackedBattleID
local myBattleRunning = false
local trackedHasWaitingList = false
local trackedMaxPlayers
local trackedMaxEvenPlayers

local lastSlotState
local slotCheckPending = false
local slotCheckAllowRing = false
local slotCheckSuppressRing = false
local lastWaitingRingTime
local lastBattleEndTime

local listeners = {}

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function MouseOutside()
	local x, y, lmb, mmb, rmb, outsideSpring = Spring.GetMouseState()
	return outsideSpring
end

local function Alert(message)
	if WG.WrapperLoopback and WG.WrapperLoopback.Alert then
		WG.WrapperLoopback.Alert(message)
	end
end

local function Notify(title, body, alertMessage)
	Alert(alertMessage or body)
	if WG.Chotify then
		local volume = (WG.Chobby and WG.Chobby.Configuration and WG.Chobby.Configuration.menuNotificationVolume) or 1
		local notification = {
			title = title,
			body = body,
			time = RING_POPUP_TIME,
		}
		if volume > 0 then
			notification.sound = RING_SOUND
			notification.soundVolume = volume * 0.5
		end
		WG.Chotify:Post(notification)
	end
end

local function IsInGame()
	if Spring.GetGameName() ~= "" then
		return true
	end
	local myInfo = lobby:GetMyInfo()
	return (myInfo and myInfo.isInGame) or false
end

local function IsMyPlayerInBattle()
	local myUserName = lobby:GetMyUserName()
	local myStatus = myUserName and lobby:GetUserBattleStatus(myUserName)
	return myStatus ~= nil and myStatus.isSpectator == false
end

local function IsActivePlayerStatus(status)
	return status ~= nil
		and status.isSpectator == false
		and (not status.allyNumber or status.allyNumber == 0)
end

local function BattleHasWaitingList(battle)
	return battle ~= nil
		and not battle.isMatchMaker
		and battle.disallowCustomTeams
		and battle.timeQueueEnabled ~= false
end

local function GetMyBattleSlotState()
	local myBattleID = lobby:GetMyBattleID()
	local myUserName = lobby:GetMyUserName()
	if not (myBattleID and myUserName) then
		return nil
	end
	local battle = lobby:GetBattle(myBattleID)
	if not BattleHasWaitingList(battle) then
		return nil
	end
	local myStatus = lobby:GetUserBattleStatus(myUserName)
	if not myStatus or myStatus.isSpectator == nil then
		return nil
	end
	if not IsActivePlayerStatus(myStatus) then
		return "spectator"
	end

	local users = battle.users
	if not users then
		return nil
	end

	local myQueueOrder = myStatus.queueOrder or 0
	local playerCount = 0
	local aheadCount = 0
	local foundSelf = false

	for i = 1, #users do
		local userName = users[i]
		local status = lobby:GetUserBattleStatus(userName)
		if IsActivePlayerStatus(status) then
			playerCount = playerCount + 1
			if userName == myUserName then
				foundSelf = true
			else
				local otherQueueOrder = status.queueOrder or 0
				if otherQueueOrder < myQueueOrder or (otherQueueOrder == myQueueOrder and userName < myUserName) then
					aheadCount = aheadCount + 1
				end
			end
		end
	end

	if not foundSelf then
		return nil
	end

	local allowedPlayers = battle.maxPlayers or 300
	local maxEvenPlayers = battle.maxEvenPlayers or 0
	if (playerCount % 2 == 1) and (playerCount <= maxEvenPlayers) then
		allowedPlayers = math.min(allowedPlayers, playerCount - 1)
	end

	if (aheadCount + 1) > allowedPlayers then
		return "waiting"
	end
	return "playing"
end

local function ResetBattleState()
	trackedBattleID = nil
	myBattleRunning = false
	trackedHasWaitingList = false
	trackedMaxPlayers = nil
	trackedMaxEvenPlayers = nil
	lastSlotState = nil
	slotCheckPending = false
	slotCheckAllowRing = false
	slotCheckSuppressRing = false
	lastWaitingRingTime = nil
	lastBattleEndTime = nil
end

local function SyncBattleState(battleID)
	ResetBattleState()
	if not battleID then
		return
	end
	local battle = lobby:GetBattle(battleID)
	trackedBattleID = battleID
	myBattleRunning = (battle and battle.isRunning) or false
	trackedHasWaitingList = BattleHasWaitingList(battle)
	trackedMaxPlayers = battle and battle.maxPlayers
	trackedMaxEvenPlayers = battle and battle.maxEvenPlayers
	slotCheckPending = true
	slotCheckSuppressRing = true
end

local function EvaluateSlotState()
	if not slotCheckPending then
		return
	end
	local allowRing = slotCheckAllowRing
	local suppressRing = slotCheckSuppressRing
	slotCheckPending = false
	slotCheckAllowRing = false
	slotCheckSuppressRing = false

	local myBattleID = lobby:GetMyBattleID()
	if not myBattleID or myBattleID ~= trackedBattleID then
		ResetBattleState()
		return
	end
	local battle = lobby:GetBattle(myBattleID)
	if not battle then
		ResetBattleState()
		return
	end

	local newSlotState = GetMyBattleSlotState()
	if not suppressRing
		and allowRing
		and not battle.isRunning
		and lastSlotState == "waiting"
		and newSlotState == "playing"
	then
		local now = Spring.GetTimer()
		local pastBattleEndGrace = not lastBattleEndTime or Spring.DiffTimers(now, lastBattleEndTime) >= POST_BATTLE_END_GRACE
		local pastCooldown = not lastWaitingRingTime or Spring.DiffTimers(now, lastWaitingRingTime) >= WAITING_RING_COOLDOWN
		if pastBattleEndGrace and pastCooldown then
			lastWaitingRingTime = now
			Notify(
				"Battle Slot Open",
				"You moved from the waiting list to the player list.",
				"Moved from waiting list to player list."
			)
		end
	end
	lastSlotState = newSlotState
end

local function RegisterListener(event, func)
	listeners[event] = func
	lobby:AddListener(event, func)
end

local function AddListeners()
	RegisterListener("OnRung", function(_, userName, message, sayTime, source)
		Alert(message)
	end)

	RegisterListener("OnVoteUpdate", function(listener, voteMessage, pollType, notify, mapPoll, candidates, votesNeeded, pollUrl, mapName)
		if notify and not lobby:GetMyIsSpectator() and MouseOutside() then
			Alert("Vote to start the battle.")
		end
	end)

	RegisterListener("OnBattleAboutToStart", function()
		if MouseOutside() then
			Alert("Zero-K battle starting!")
		end
	end)

	RegisterListener("OnJoinBattle", function(_, battleID)
		SyncBattleState(battleID)
	end)

	RegisterListener("OnLeaveBattle", function()
		ResetBattleState()
	end)

	RegisterListener("OnBattleClosed", function(_, battleID)
		if battleID == trackedBattleID then
			ResetBattleState()
		end
	end)

	RegisterListener("OnDisconnected", function()
		ResetBattleState()
	end)

	RegisterListener("OnBattleIngameUpdate", function(_, battleID, isRunning)
		if battleID ~= lobby:GetMyBattleID() then
			return
		end
		if battleID ~= trackedBattleID then
			SyncBattleState(battleID)
			return
		end
		local wasRunning = myBattleRunning
		myBattleRunning = isRunning and true or false
		slotCheckPending = true
		slotCheckSuppressRing = true

		if wasRunning and not isRunning then
			lastBattleEndTime = Spring.GetTimer()
			local battle = lobby:GetBattle(battleID)
			if battle and not battle.isMatchMaker and IsMyPlayerInBattle() and not IsInGame() then
				Notify(
					"Battle Ended",
					(battle.title or "Your battle") .. " has ended.",
					"Battle ended."
				)
			end
		end
	end)

	RegisterListener("OnLeftBattle", function(_, battleID, userName)
		if userName == lobby:GetMyUserName() then
			ResetBattleState()
			return
		end
		if not trackedBattleID or battleID ~= trackedBattleID or battleID ~= lobby:GetMyBattleID() then
			return
		end
		local status = lobby:GetUserBattleStatus(userName)
		if status and status.owner then
			return
		end
		slotCheckPending = true
		slotCheckAllowRing = true
	end)

	RegisterListener("OnUpdateUserBattleStatus", function(_, userName, status, recommendUpdate, changedAllyTeam, changedSpectator)
		if not trackedBattleID or trackedBattleID ~= lobby:GetMyBattleID() or (status and status.owner) then
			return
		end
		slotCheckPending = true
		if userName == lobby:GetMyUserName() then
			if changedSpectator or changedAllyTeam then
				slotCheckSuppressRing = true
			end
		elseif changedSpectator or changedAllyTeam then
			slotCheckAllowRing = true
		end
	end)

	RegisterListener("OnUpdateBattleInfo", function(_, battleID, battleInfo)
		if not trackedBattleID or battleID ~= trackedBattleID or battleID ~= lobby:GetMyBattleID() then
			return
		end
		local battle = lobby:GetBattle(battleID)
		if not battle then
			return
		end
		local hasWaitingList = BattleHasWaitingList(battle)
		if hasWaitingList ~= trackedHasWaitingList then
			trackedHasWaitingList = hasWaitingList
			trackedMaxPlayers = battle.maxPlayers
			trackedMaxEvenPlayers = battle.maxEvenPlayers
			slotCheckPending = true
			slotCheckSuppressRing = true
		elseif battle.maxPlayers ~= trackedMaxPlayers or battle.maxEvenPlayers ~= trackedMaxEvenPlayers then
			trackedMaxPlayers = battle.maxPlayers
			trackedMaxEvenPlayers = battle.maxEvenPlayers
			slotCheckPending = true
			slotCheckAllowRing = true
		end
	end)
end

function widget:Update()
	EvaluateSlotState()
end

function widget:Initialize()
	CHOBBY_DIR = LUA_DIRNAME .. "widgets/chobby/"
	VFS.Include(LUA_DIRNAME .. "widgets/chobby/headers/exports.lua", nil, VFS.RAW_FIRST)

	AddListeners()
	if lobby and lobby:GetMyBattleID() then
		SyncBattleState(lobby:GetMyBattleID())
	end
end

function widget:Shutdown()
	if lobby then
		for event, func in pairs(listeners) do
			lobby:RemoveListener(event, func)
		end
	end
	listeners = {}
	ResetBattleState()
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
