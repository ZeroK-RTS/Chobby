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

local NotificationHandler = {}

local forcedVolumeCount = 0
local savedVolumeUi, savedVolumeMaster

local function RestoreVolume()
	forcedVolumeCount = forcedVolumeCount - 1
	if forcedVolumeCount == 0 then
		Spring.SetConfigString("snd_volui", savedVolumeUi)
		Spring.SetConfigString("snd_volmaster", savedVolumeMaster)
	end
end

function NotificationHandler.PlaySound(soundFile)
	local volume = WG.Chobby.Configuration.menuNotificationVolume or 1
	if volume <= 0 then
		return
	end
	-- Save the user's volume only once, so overlapping notifications restore it.
	if forcedVolumeCount == 0 then
		savedVolumeUi = Spring.GetConfigString("snd_volui")
		savedVolumeMaster = Spring.GetConfigString("snd_volmaster")
	end
	forcedVolumeCount = forcedVolumeCount + 1

	-- These are defaults. Should be audible enough.
	Spring.SetConfigString("snd_volui", 100)
	Spring.SetConfigString("snd_volmaster", 60)
	Spring.PlaySoundFile(soundFile, volume, "ui")
	WG.Delay(RestoreVolume, 10)
end

local function MouseOutside()
	local x, y, lmb, mmb, rmb, outsideSpring = Spring.GetMouseState()
	return outsideSpring
end

local function AddListeners()
	local function OnRung(_, userName, message, sayTime, source)
		WG.WrapperLoopback.Alert(message)
	end
	lobby:AddListener("OnRung", OnRung)

	local function OnVoteUpdate(listener, voteMessage, pollType, notify, mapPoll, candidates, votesNeeded, pollUrl, mapName)
		if notify and not lobby:GetMyIsSpectator() and MouseOutside() then
			WG.WrapperLoopback.Alert("Vote to start the battle.")
		end
	end
	lobby:AddListener("OnVoteUpdate", OnVoteUpdate)

	local function OnBattleAboutToStart()
		if MouseOutside() then
			WG.WrapperLoopback.Alert("Zero-K battle starting!")
		end
	end
	lobby:AddListener("OnBattleAboutToStart", OnBattleAboutToStart)
end

function widget:Initialize()
	CHOBBY_DIR = LUA_DIRNAME .. "widgets/chobby/"
	VFS.Include(LUA_DIRNAME .. "widgets/chobby/headers/exports.lua", nil, VFS.RAW_FIRST)

	WG.NotificationHandler = NotificationHandler
	AddListeners()
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
