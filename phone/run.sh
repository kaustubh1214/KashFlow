#!/bin/bash
# Starts an emulated phone and runs phone/check.py on it.
# Usage: phone/run.sh <android version> <graphics> <apk> [more emulator options]
set -e
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
# Both tools must look for the phone in the same place.
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"
image="system-images;android-$1;google_apis;x86_64"
out="$(dirname "$0")/out"
mkdir -p "$out"

# Lets the emulator use the processor directly.
sudo chmod 666 /dev/kvm

for _ in 1 2 3; do # Downloads fail now and then.
  (yes || true) | sdkmanager --install emulator platform-tools "$image" > "$out/install.txt" 2>&1 && break
  sleep 10
done
echo no | avdmanager create avd -n phone -k "$image" -d pixel_6 --force >> "$out/install.txt" 2>&1
emulator -version 2> /dev/null | head -1 || true

start=()
if [ "$2" = host ]; then
  # Draws with Linux's own software graphics instead of the emulator's.
  sudo apt-get update -qq > /dev/null
  sudo apt-get install -yqq xvfb mesa-vulkan-drivers libgl1-mesa-dri libglx-mesa0 libegl1 libvulkan1 >> "$out/install.txt" 2>&1
  start=(xvfb-run -a -s "-screen 0 1280x2600x24")
fi

ulimit -c 0
(
  code=0
  "${start[@]}" emulator @phone -no-window -gpu "$2" -cores 4 -memory 4096 -no-snapshot \
    -noaudio -no-boot-anim -camera-back none "${@:4}" -verbose || code=$?
  echo "the emulator ended with exit code $code"
) > "$out/emulator.txt" 2>&1 &
phone=$!

for _ in $(seq 100); do
  [ "$(timeout 10 adb shell getprop sys.boot_completed 2> /dev/null | tr -d '\r')" = 1 ] && break
  kill -0 $phone || { echo "Error: the emulator did not start"; tail -5 "$out/emulator.txt"; exit 1; }
  sleep 3
done

# A small tool that hands the phone an SMS, see phone/Sms.java.
jar=$(ls -d "$ANDROID_HOME"/platforms/android-3[0-9]/android.jar | tail -1)
d8=$(ls "$ANDROID_HOME"/build-tools/3*/d8 | tail -1)
javac -nowarn -source 11 -target 11 -cp "$jar" -d /tmp/sms "$(dirname "$0")/Sms.java" 2>> "$out/install.txt"
"$d8" --lib "$jar" --output /tmp/sms /tmp/sms/Sms.class

# The stand-in for a UPI app, see phone/payer.
payer="$(cd "$(dirname "$0")/payer" && pwd)"
tools="$(dirname "$d8")"
mkdir -p /tmp/payer
"$tools/aapt2" link -o /tmp/payer/raw.apk -I "$jar" --manifest "$payer/AndroidManifest.xml"
javac -nowarn -source 11 -target 11 -cp "$jar" -d /tmp/payer "$payer/Payer.java" 2>> "$out/install.txt"
"$d8" --lib "$jar" --min-api 26 --output /tmp/payer /tmp/payer/payer/Payer.class
(cd /tmp/payer && zip -q raw.apk classes.dex)
"$tools/zipalign" -f 4 /tmp/payer/raw.apk /tmp/payer/payer.apk
keytool -genkeypair -keystore /tmp/payer/key.jks -storepass android -alias test \
  -keyalg RSA -validity 30 -dname CN=test 2>> "$out/install.txt"
"$tools/apksigner" sign --ks /tmp/payer/key.jks --ks-pass pass:android /tmp/payer/payer.apk

set +e
adb logcat -v time '*:W' flutter:V Flutter:V > "$out/logcat.txt" 2>&1 &
python3 -u "$(dirname "$0")/check.py" "$3" 2>&1 | tee "$out/result.txt"
code=${PIPESTATUS[0]}
[ "$code" = 0 ] || grep -aiE "fatal|crash|signal|abort|segfault|terminat|exit code" "$out/emulator.txt" | tail -8 | sed 's/^/Error: emulator: /'
adb emu kill > /dev/null 2>&1
exit "$code"
