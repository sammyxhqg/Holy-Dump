#!/usr/bin/env bash
# Hält die lokalen Server am Laufen: die drei Rojo-Server (Lobby 34872, Spiel 34873, Arena 34874),
# den Dateiserver für Studio (8765, Bauskripte und Mesh-Daten) und den Empfänger der Mesh-IDs
# (8766, tools/import_ids.py). Prüft alle paar Sekunden und startet einen ausgefallenen neu.
#   bash tools/rojo_watchdog.sh            (im Repo-Ordner, läuft bis zum Beenden)
# Logs: tools/.rojo_<name>.log (nicht im Repo)

cd "$(dirname "$0")/.." || exit 1

declare -A PROJECTS=(
	[34872]="lobby.project.json"
	[34873]="game.project.json"
	[34874]="arena.project.json"
)

alive() {
	curl -s -m 4 "http://127.0.0.1:$1/api/rojo" > /dev/null
}

while true; do
	if ! curl -s -m 4 -o /dev/null "http://127.0.0.1:8765/assets/catalog.json"; then
		echo "$(date '+%H:%M:%S') Dateiserver (Port 8765) neu gestartet"
		python -m http.server 8765 --bind 127.0.0.1 >> tools/.rojo_files.log 2>&1 &
		sleep 2
	fi
	# (8766 antwortet auf GET mit 501 – für curl zählt jede Antwort als erreichbar)
	if ! curl -s -m 4 -o /dev/null "http://127.0.0.1:8766/"; then
		echo "$(date '+%H:%M:%S') ID-Empfänger (Port 8766) neu gestartet"
		python tools/import_ids.py serve 8766 >> tools/.rojo_ids.log 2>&1 &
		sleep 2
	fi
	for port in "${!PROJECTS[@]}"; do
		if ! alive "$port"; then
			# zweite Chance: unter Last antwortet Rojo manchmal träge
			sleep 2
			if ! alive "$port"; then
				project="${PROJECTS[$port]}"
				echo "$(date '+%H:%M:%S') Rojo $project (Port $port) neu gestartet"
				rojo serve "$project" --port "$port" >> "tools/.rojo_${project%%.*}.log" 2>&1 &
				sleep 3
			fi
		fi
	done
	sleep 6
done
