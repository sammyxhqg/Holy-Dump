--!strict
-- Welche Musik in welcher Spielphase läuft, je Place. Namen verweisen auf Config.Sounds.

return table.freeze({
	Lobby = table.freeze({
		Title = "TitleTheme",
		Transition = "TitleTheme",
		Lobby = "LobbyTheme",
		Map = "MapTheme",
	}),
	Game = table.freeze({
		Loading = "LobbyTheme",
		Playing = "LevelTheme",
		Paused = "LevelTheme",
		Results = "LobbyTheme",
	}),
})
