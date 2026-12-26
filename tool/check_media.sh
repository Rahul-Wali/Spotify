#!/usr/bin/env bash
# Run only on an unlocked Android 16 QA device with a swipe-only lock.
# Start Solar Flare from Made for you first, with autoplay on and shuffle
# and repeat off. This leaves playback paused and wakes the device.
set -eu
device="${1:?Pass the test device serial shown by adb devices}"
function device_shell() {
  adb -s "$device" shell "$@"
}
function expect_media() {
  local snapshot
  snapshot="$(device_shell dumpsys media_session | tr -d '\r')"
  # A different app's media session could otherwise satisfy the assertions.
  grep -q 'Media button session is com.pulsemusic.app/' <<<"$snapshot" || return 1
  local session
  session="$(awk '
    /package=com.pulsemusic.app/ {capture=1}
    /package=/ && !/package=com.pulsemusic.app/ {capture=0}
    capture && /state=PlaybackState|metadata: size/ {print}
  ' <<<"$snapshot")"
  printf '%s\n' "$session"
  grep -q "state=$1(" <<<"$session" || return 1
  grep -q "description=$2," <<<"$session" || return 1
}
expect_media PLAYING 'Solar Flare'
device_shell input keyevent KEYCODE_HOME
trap 'device_shell input keyevent KEYCODE_WAKEUP' EXIT
device_shell input keyevent KEYCODE_SLEEP
for attempt in {1..27}; do
  sleep 1
  if expect_media PLAYING 'Velvet Hour' >/dev/null; then break; fi
done
device_shell dumpsys power | grep -E 'mWakefulness=(Asleep|Dozing)'
expect_media PLAYING 'Velvet Hour'
device_shell cmd media_session dispatch pause
sleep 1
expect_media PAUSED 'Velvet Hour'
device_shell cmd media_session dispatch play
sleep 1
expect_media PLAYING 'Velvet Hour'
device_shell cmd media_session dispatch pause
sleep 1
expect_media PAUSED 'Velvet Hour'
echo 'Screen-off playback and media transport passed.'
