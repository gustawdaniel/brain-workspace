#!/usr/bin/env bash
# update.sh — aktualizuje całą instalację Brain OS z jednego miejsca.
#
#   ./update.sh            wszystko po kolei
#   ./update.sh code mac   tylko wybrane części: code | server | mac | ios
#
# Źródła: wyłącznie publiczne repozytoria i ich wydania na GitHubie (binarki buduje CI)
# oraz serwer Twojej instalacji (obrazy usług, instalator kolektorów /agents/).
# Konfiguracja: ~/.config/brain/env (BRAIN_HOST; opcjonalnie BRAIN_SSH, np. debian@ams).
# Skrypt jest idempotentny: można go uruchamiać, ile razy się chce.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
WORKSPACE="$PWD"

[ -f "${HOME}/.config/brain/env" ] && . "${HOME}/.config/brain/env"
BRAIN_HOST="${BRAIN_HOST:-}"
BRAIN_SSH="${BRAIN_SSH:-debian@${BRAIN_HOST}}"
GH="https://github.com/gustawdaniel"
OS="$(uname -s)"
case "$(uname -m)" in x86_64|amd64) ARCH=amd64 ;; arm64|aarch64) ARCH=arm64 ;; *) ARCH="$(uname -m)" ;; esac

PARTS=("$@")
[ ${#PARTS[@]} -eq 0 ] && PARTS=(code server mac ios)
want() { local p; for p in "${PARTS[@]}"; do [ "$p" = "$1" ] && return 0; done; return 1; }

declare -a SUMMARY=()
ok()   { SUMMARY+=("✅ $1"); echo "✅ $1"; }
warn() { SUMMARY+=("⚠️  $1"); echo "⚠️  $1" >&2; }
step() { echo; echo "== $1"; }

# Pobiera plik z najnowszego wydania repozytorium: fetch <repo> <plik> <cel>
fetch() {
	local tmp; tmp="$(mktemp)"
	if curl -fsSL "${GH}/$1/releases/latest/download/$2" -o "$tmp"; then
		mv "$tmp" "$3"
	else
		rm -f "$tmp"; return 1
	fi
}
latest() { curl -fsSI "${GH}/$1/releases/latest" 2>/dev/null | awk -F/ 'tolower($1) ~ /^location/ {print $NF}' | tr -d '\r'; }

# --- 1. Kod: workspace i wszystkie repozytoria -------------------------------------
if want code; then
	step "kod (~/$(basename "$WORKSPACE") i repozytoria)"
	if git pull --ff-only --quiet; then ok "workspace: $(git log -1 --format='%cs %s' | cut -c1-60)"; else warn "workspace: git pull nie przeszedł (lokalne zmiany?)"; fi
	./sync.sh && ok "repozytoria zsynchronizowane" || warn "sync.sh zgłosił problemy (szczegóły wyżej)"
fi

# --- 2. Serwer: najnowsze obrazy wszystkich usług -------------------------------------
if want server; then
	step "serwer ${BRAIN_HOST:-?}"
	if [ -z "$BRAIN_HOST" ]; then
		warn "serwer: brak BRAIN_HOST w ~/.config/brain/env"
	elif ssh -o ConnectTimeout=10 "$BRAIN_SSH" 'sudo incus exec apps -- sh -c '"'"'
		for f in /home/*/*/compose.yaml; do
			[ -f "$f" ] || continue
			u=$(stat -c %U "$f"); d=$(dirname "$f")
			echo "-- $(basename "$d")"
			su - "$u" -c "cd $d && docker compose pull -q && docker compose up -d --remove-orphans 2>&1 | grep -vE \"Running|Waiting|Healthy\" || true"
		done'"'"' </dev/null'; then
		ok "serwer: usługi na najnowszych obrazach"
		ssh "$BRAIN_SSH" 'brain doctor' </dev/null 2>&1 | grep -E "✓|❌|○|●" | head -20
	else
		warn "serwer: aktualizacja przez ssh ${BRAIN_SSH} nie przeszła"
	fi
fi

# --- 3. Ten komputer: narzędzia, CLI, kolektory, wtyczka -------------------------------
if want mac; then
	step "ten komputer (${OS}/${ARCH})"
	if command -v brew >/dev/null 2>&1; then
		brew update --quiet && brew upgrade --quiet && ok "Homebrew: pakiety aktualne" || warn "Homebrew: brew upgrade zgłosił błąd"
	fi
	if command -v claude >/dev/null 2>&1; then
		claude update >/dev/null 2>&1 && ok "Claude Code: $(claude --version 2>/dev/null)" || warn "Claude Code: claude update nie przeszedł"
	fi

	# CLI brain z wydania brain-cli
	os_l="$(echo "$OS" | tr '[:upper:]' '[:lower:]')"
	dest="$(command -v brain || true)"
	{ [ -n "$dest" ] && [ -w "$dest" ]; } || { dest="${HOME}/.local/bin/brain"; mkdir -p "${HOME}/.local/bin"; }
	if fetch brain-cli "brain-${os_l}-${ARCH}" "${dest}.new"; then
		chmod 0755 "${dest}.new" && mv "${dest}.new" "$dest" && ok "brain CLI: $("$dest" --version 2>/dev/null)"
	else
		warn "brain CLI: brak binarki brain-${os_l}-${ARCH} w wydaniu brain-cli"
	fi

	# Kolektory: ponowna instalacja tych, które są zainstalowane (instalator z serwera)
	comps=()
	if [ "$OS" = Darwin ]; then
		la="${HOME}/Library/LaunchAgents"
		[ -f "$la/com.brain.window-tracker.plist" ] && comps+=(window-tracker)
		[ -f "$la/com.brain.keylogger.plist" ] && comps+=(keylogger)
		[ -f "$la/com.brain.browser-sync.plist" ] && comps+=(browser)
		[ -f "$la/com.brain.atuin-forwarder.plist" ] && comps+=(atuin)
	else
		ud="${HOME}/.config/systemd/user"
		[ -f "$ud/window-tracker.service" ] && comps+=(window-tracker)
		[ -f "$ud/keylogger.service" ] && comps+=(keylogger)
		[ -f "$ud/brain-browser-sync.timer" ] && comps+=(browser)
	fi
	if [ ${#comps[@]} -gt 0 ] && [ -n "$BRAIN_HOST" ]; then
		pw=""
		[ -f "${HOME}/.config/brain/browser-sync.env" ] && pw="$(sed -n 's/^CLICKHOUSE_PASSWORD=//p' "${HOME}/.config/brain/browser-sync.env" | tr -d "'\"")"
		inst="$(mktemp)"
		if curl -fsSL "http://${BRAIN_HOST}/agents/install.sh" -o "$inst"; then
			args=(--server "$BRAIN_HOST"); [ -n "$pw" ] && args+=(--password "$pw")
			for c in "${comps[@]}"; do
				bash "$inst" "$c" "${args[@]}" >/dev/null 2>&1 && ok "kolektor ${c}" || warn "kolektor ${c}: instalator zgłosił błąd (uruchom: bash <(curl -fsSL http://${BRAIN_HOST}/agents/install.sh) ${c} --server ${BRAIN_HOST})"
			done
		else
			warn "kolektory: serwer nie podaje http://${BRAIN_HOST}/agents/install.sh"
		fi
		rm -f "$inst"
	fi

	# Watcher rozmów agentów (Claude Code, Codex, Goose…): działa z klonu llm-archive
	if [ "$OS" = Darwin ] && [ -f "${HOME}/Library/LaunchAgents/com.brain.llm-agent-watcher.plist" ] && [ -d "${WORKSPACE}/llm-archive" ]; then
		if (cd "${WORKSPACE}/llm-archive" && uv sync --no-dev -q) 2>/dev/null; then
			launchctl kickstart -k "gui/$(id -u)/com.brain.llm-agent-watcher" 2>/dev/null
			ok "watcher llm-archive: zależności aktualne, zrestartowany"
		else
			warn "watcher llm-archive: uv sync nie przeszedł (brew install uv?)"
		fi
	fi

	# Wtyczka Safari + demon wtyczki (z wydania llm-archive)
	if [ "$OS" = Darwin ] && [ -d "${HOME}/Applications/Brain LLM Sync.app" ]; then
		tmp="$(mktemp -d)"
		if fetch llm-archive Brain-LLM-Sync-safari-macos.zip "$tmp/app.zip"; then
			rm -rf "${HOME}/Applications/Brain LLM Sync.app"
			ditto -x -k "$tmp/app.zip" "${HOME}/Applications/" && xattr -dr com.apple.quarantine "${HOME}/Applications/Brain LLM Sync.app" 2>/dev/null
			ok "wtyczka Safari: $(latest llm-archive) (włącz ją ponownie w Safari → Ustawienia → Rozszerzenia, jeśli zniknie)"
		else
			warn "wtyczka Safari: brak Brain-LLM-Sync-safari-macos.zip w wydaniu llm-archive"
		fi
		if fetch llm-archive brain-llm-logger.py "${HOME}/.local/bin/brain-llm-logger.py"; then
			launchctl kickstart -k "gui/$(id -u)/com.brain.llm-extension-logger" 2>/dev/null
			ok "demon wtyczki: zrestartowany"
		fi
		rm -rf "$tmp"
	fi
fi

# --- 4. iPhone: najnowsza aplikacja do zainstalowania -----------------------------------
if want ios && [ -d "${HOME}/brain-ios" ]; then
	step "iPhone (~/brain-ios)"
	d="${HOME}/brain-ios"
	fetch brain-companion Brain-Companion-unsigned.ipa "$d/Brain-Companion-unsigned.ipa" \
		&& ok "Brain Companion: $(latest brain-companion) pobrane" || warn "Brain Companion: brak .ipa w wydaniu"
	if [ "$OS" = Darwin ] && fetch ios-sideload ios-sideload-darwin-universal "$d/ios-sideload.new"; then
		chmod 0755 "$d/ios-sideload.new" && mv "$d/ios-sideload.new" "$d/ios-sideload"
		if fetch ios-sideload ios-install "$d/ios-install.new"; then
			# ios-install korzysta z Pythona z pymobiledevice3 w ~/brain-ios/.venv
			sed "1s|.*|#!${d}/.venv/bin/python|" "$d/ios-install.new" > "$d/ios-install" && chmod 0755 "$d/ios-install" && rm -f "$d/ios-install.new"
		fi
		if [ -x "$d/.venv/bin/python" ]; then
			if command -v uv >/dev/null 2>&1; then uv pip install -q --upgrade --python "$d/.venv/bin/python" pymobiledevice3
			else "$d/.venv/bin/python" -m pip install -q --upgrade pymobiledevice3; fi 2>/dev/null
		fi
		ok "ios-sideload: $(latest ios-sideload)"
	fi
	echo "   Instalacja na telefonie (iPhone odblokowany, w Tailscale), w zwykłym Terminalu:"
	echo "   cd ~/brain-ios && ./ios-sideload --device-ip <IP iPhone'a> --pairing ~/brain-ios/pairing.plist \\"
	echo "     --ipa ~/brain-ios/Brain-Companion-unsigned.ipa --installer ~/brain-ios/ios-install --state-dir ~/brain-ios/state"
fi

echo
echo "== podsumowanie"
printf '%s\n' "${SUMMARY[@]}"
