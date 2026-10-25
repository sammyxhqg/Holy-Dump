#!/usr/bin/env bash
# Hält die lokalen Server am Laufen. Zwei Umgebungen, jede in ihrem eigenen Ordner:
#
#   dev  (Ordner StarfallCode, Entwicklung, z. B. Branch world-2) – Ports 34872/34873/34874,
#        dazu der Dateiserver für Studio (8765, Bauskripte und Mesh-Daten) und der Empfänger
#        der Mesh-IDs (8766, tools/import_ids.py)
#   live (Ordner StarfallCode-live, Branch master = das echte Spiel) – Ports 34882/34883/34884
#
# Jeder Rojo-Server dient eine <name>.<env>.project.json mit Place-Sperre (tools/rojo_projects.py):
# das Plugin verbindet sich nur mit den Places dieser Umgebung, ein falscher Port wird abgelehnt.
# Prüft alle paar Sekunden und startet einen ausgefallenen Server neu.
#   bash tools/rojo_watchdog.sh            (dev, im Ordner StarfallCode)
#   bash tools/rojo_watchdog.sh live       (live, im Ordner StarfallCode-live)
# Logs: tools/.rojo_<name>_<env>.log (nicht im Repo)

cd "$(dirname "$0")/.." || exit 1

ENV="${1:-dev}"
declare -A PROJECTS
case "$ENV" in
	dev) PROJECTS=([34872]="lobby" [34873]="game" [34874]="arena") ;;
	live) PROJECTS=([34882]="lobby" [34883]="game" [34884]="arena") ;;
	*)
		echo "Umgebung: dev oder live"
		exit 1
		;;
esac

alive() {
	curl -s -m 4 "http://127.0.0.1:$1/api/rojo" > /dev/null
}

python tools/rojo_projects.py "$ENV" || exit 1

while true; do
	if [ "$ENV" = dev ]; then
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
	fi
	for port in "${!PROJECTS[@]}"; do
		if ! alive "$port"; then
			# zweite Chance: unter Last antwortet Rojo manchmal träge
			sleep 2
			if ! alive "$port"; then
				name="${PROJECTS[$port]}"
				# Place-IDs frisch aus Places.luau, falls sie sich geändert haben
				python tools/rojo_projects.py "$ENV" > /dev/null
				echo "$(date '+%H:%M:%S') Rojo $name.$ENV (Port $port) neu gestartet"
				rojo serve "$name.$ENV.project.json" --port "$port" >> "tools/.rojo_${name}_$ENV.log" 2>&1 &
				sleep 3
			fi
		fi
	done
	sleep 6
done
