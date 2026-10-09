--!strict
-- Credits-Einträge. RoleKey/NameKeys werden lokalisiert, Names bleiben wie sie sind.

export type CreditEntry = {
	RoleKey: string,
	Names: { string }?,
	NameKeys: { string }?,
}

local Credits: { CreditEntry } = {
	{ RoleKey = "credits.role.creator", Names = { "SammyxHQG" } },
	{ RoleKey = "credits.role.design", Names = { "SammyxHQG" } },
	{ RoleKey = "credits.role.tech", Names = { "Rojo", "React-Lua (jsdotlua)", "Blender" } },
	{ RoleKey = "credits.role.thanks", NameKeys = { "credits.thanks.players" } },
}

return table.freeze(Credits)
