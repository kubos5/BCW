#!/bin/zsh
# Cattura una schermata della demo con l'ora ferma a mercoledì 3 febbraio 2027, 09:41.
# cattura.sh ios|watch <udid> <file.png> <secondi di attesa> [altri argomenti dell'app]
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
kind=$1 udid=$2 out=$3 pause=$4; shift 4
here=${0:A:h}; lib=${TMPDIR:-/tmp}/bcw-orologio-$kind.dylib
if [[ ! -f $lib || $here/orologio.c -nt $lib ]]; then
  if [[ $kind == watch ]]; then sdk=watchsimulator; min=-mwatchos-simulator-version-min=26.0; else sdk=iphonesimulator; min=-mios-simulator-version-min=26.0; fi
  xcrun -sdk $sdk clang -arch arm64 $min -dynamiclib $here/orologio.c -o $lib && codesign -s - -f $lib || exit 1
fi
if [[ $kind == watch ]]; then
  app=com.bcw-classeviva.app.watchkitapp; args=(-demoMode YES -BCWTimetableDemo YES -accentColor "#6750a4")
else
  app=com.bcw-classeviva.app
  args=(-demoMode YES -BCWOnboarding NO -BCWVariant appStore -BCWPlus unlocked -BCWAccent "#6750A4" -appIconColor mattone -BCWLiquidGlass NO)
fi
SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=$lib SIMCTL_CHILD_FAKE_EPOCH=$(TZ=Europe/Rome date -j -f "%Y-%m-%d %H:%M:%S" "2027-02-03 09:41:00" +%s) \
  xcrun simctl launch --terminate-running-process $udid $app $args "$@" >/dev/null
sleep $pause
xcrun simctl io $udid screenshot --type=png "$out" 2>/dev/null
