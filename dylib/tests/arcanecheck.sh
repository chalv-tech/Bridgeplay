#!/bin/sh
# Exercise the actual mode selection and final argv construction without starting Steam.
# shellcheck disable=SC2016 # The child script expands these variables.
set -eu
src=${1:-dylib/feats/compat_run.sh}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME="$work/home"
root="$HOME/Library/Application Support/ArcaneMP/Bridgeplay"
id=12ABCDEF-1234-1234-1234-123456789ABC
client=$root/$id
steam="$work/Program Files (x86)/Steam"
apps="$work/External Volume/steamapps"
game="$apps/common/Hogwarts Legacy"
mkdir -p "$client" "$steam" "$game/Phoenix/Binaries/Win64"
touch "$game/Phoenix/Binaries/Win64/HogwartsLegacy.exe"
for f in ArcaneMPLauncher.exe ArcaneMPClient.dll MafiaHubUpdater.exe cef_subprocess.exe fw_steam_api64.dll libcef.dll; do
  echo mock > "$client/$f"
done
for f in steamclient64.dll steam.exe lsteamclient.dll lsteamclient.so; do echo mock > "$steam/$f"; done
{
  cat <<'SH'
set -eu
log=/dev/null
show_alert() { echo "$1"; }
alert_language() { :; }
launch_step() { :; }
alert_text() { echo "$1"; }
osascript() { cat >/dev/null; echo "${choice:-cancel}"; }
shim_exe=steam.exe
game_cwd=original
SH
  sed -n '/^arcane_choose() {$/,/^mark "runner check"$/p' "$src" | sed '$d'
  sed -n '/^if \[ "$arcane_mode" = multi \]; then$/,/^for name in \$(env .*CX_APPLEGPTK/p' "$src" | sed '$d'
  printf '%s\n' 'printf "%s\n" "$game_cwd" "$@"'
} > "$work/run"
run() {
  app_id="${app:-990080}" verb="${action:-waitforexitandrun}" STEAM_COMPAT_INSTALL_PATH="$game" \
    backend="${graphics:-d3dmetal}" prefix_steam="$steam" choice="${answer:-cancel}" \
    sh "$work/run" "$game/HogwartsLegacy.exe" "$@"
}
same() { if [ "$1" != "$2" ]; then printf 'FAIL: expected [%s], got [%s]\n' "$1" "$2"; exit 1; fi; }
single=$(printf '%s\n' original --args steam.exe "$game/HogwartsLegacy.exe" "two words" "-game")
multi=$(printf '%s\n' "$client" --env "STEAM_COMPAT_LIBRARY_PATHS=$apps" --args steam.exe "$client/ArcaneMPLauncher.exe")
same "$single" "$(run 'two words' -game)"
printf '%s\n' "$id" > "$root/active"
same "$single" "$(run 'two words' -bridgeplay-singleplayer -game)"
same "$single" "$(answer=single run 'two words' -game)"
same "" "$(run)"
same "$multi" "$(answer=multi run)"
same "$multi" "$(run -bridgeplay-arcanemp 'two words' -game)"
same "$single" "$(app=42 run 'two words' -game)"
same "$single" "$(action=run run 'two words' -game)"
same "$single" "$(action=runinprefix run 'two words' -game)"
if graphics=dxmt run -bridgeplay-arcanemp; then exit 1; fi
rm "$steam/steamclient64.dll"
if run -bridgeplay-arcanemp; then exit 1; fi
echo mock > "$steam/steamclient64.dll"
mv "$client/libcef.dll" "$client/other"
if run -bridgeplay-arcanemp; then exit 1; fi
ln -s other "$client/libcef.dll"
if run -bridgeplay-arcanemp; then exit 1; fi
echo '../outside' > "$root/active"
if run -bridgeplay-arcanemp; then exit 1; fi
same "$single" "$(run -bridgeplay-singleplayer 'two words' -game)"
echo "==> arcanecheck: choice, routing, arguments, helpers and dependency failures passed"
