#!/bin/bash

set -u

SESSION_NAME="main"

start_tmux() {
	exec tmux new-session -A -s "$SESSION_NAME"
}

if ! sessions_output=$(tmux list-sessions -F "#{session_name}" 2>&1); then
	if [[ "$sessions_output" == *"no server running"* ]] || [[ "$sessions_output" == *"error connecting"* ]]; then
		echo "no tmux server running, starting tmux"
		start_tmux
	fi
	echo "could not talk to the tmux server: $sessions_output"
	echo "the new tmux binary may not be compatible with the running server"
	echo "your last continuum save is $(readlink "${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect/last")"
	echo "if that save is recent enough, run 'pkill -x tmux' and then start tmux"
	exit 1
fi

server_version=$(tmux display-message -p "#{version}")
client_version=$(tmux -V | sed 's/^tmux //')
echo "server version: $server_version"
echo "client version: $client_version"

save_script=$(tmux show-options -gqv @resurrect-save-script-path)
if [ -z "$save_script" ] || [ ! -x "$save_script" ]; then
	echo "could not find the tmux-resurrect save script"
	exit 1
fi

resurrect_dir=$(tmux show-options -gqv @resurrect-dir)
resurrect_dir="${resurrect_dir:-${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect}"
resurrect_dir="${resurrect_dir/#\~/$HOME}"
last_file="$resurrect_dir/last"

echo "saving tmux state"
if ! "$save_script" quiet; then
	echo "the save script failed, not restarting"
	exit 1
fi

if [ ! -s "$last_file" ]; then
	echo "the save file $last_file is missing or empty, not restarting"
	exit 1
fi

saved_sessions=$(awk -F '\t' '$1 == "pane" { print $2 }' "$last_file" | sort -u)
missing_sessions=0
while IFS= read -r session; do
	if ! grep -qxF "$session" <<<"$saved_sessions"; then
		echo "session '$session' is not in the save file"
		missing_sessions=1
	fi
done <<<"$sessions_output"

if [ "$missing_sessions" -ne 0 ]; then
	echo "the save is incomplete, not restarting"
	exit 1
fi

echo "saved $(wc -l <<<"$saved_sessions" | tr -d ' ') sessions to $(readlink "$last_file")"

if [ -n "${TMUX:-}" ]; then
	echo "killing the tmux server, open a new terminal window to restore"
	sleep 1
	exec tmux kill-server
fi

echo "killing the tmux server"
tmux kill-server

for _ in $(seq 1 50); do
	if ! pgrep -x tmux >/dev/null; then
		break
	fi
	sleep 0.1
done

if pgrep -x tmux >/dev/null; then
	echo "a tmux process is still running, continuum will not auto-restore"
	echo "run 'pkill -x tmux', then start tmux and press <prefix> + Ctrl-r"
	exit 1
fi

echo "starting tmux"
start_tmux
