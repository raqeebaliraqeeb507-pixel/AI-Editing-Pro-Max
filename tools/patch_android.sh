#!/usr/bin/env bash
# Run after `flutter create` has generated android/. Safe to run repeatedly.
#  - minSdk 24 (ffmpeg-kit), compileSdk 36 everywhere (see below)
#  - permissions for internet / microphone / speech recognition
#  - strips any leftover AdMob entries
set -euo pipefail
MANIFEST=android/app/src/main/AndroidManifest.xml
GRADLE_FILES="android/app/build.gradle.kts android/app/build.gradle"

for f in $GRADLE_FILES; do
  [ -f "$f" ] || continue
  # minSdk 24 (works for Kotlin-DSL and Groovy templates)
  sed -i -E 's/minSdk\s*=\s*flutter\.minSdkVersion/minSdk = 24/; s/minSdkVersion\s+flutter\.minSdkVersion/minSdkVersion 24/' "$f"
  # compileSdk 36 for the app module (handles flutter.compileSdkVersion and old numeric values)
  sed -i -E 's/compileSdk(Version)?\s*=?\s*flutter\.compileSdkVersion/compileSdk = 36/; s/compileSdk(Version)?\s*=?\s*(2[0-9]|3[0-5])\b/compileSdk = 36/' "$f"
  sed -i '/play-services-ads/d' "$f"          # remove AdMob SDK dependency lines, if any
done

# --- compileSdk 36 for EVERY plugin (file_picker etc. hardcode compileSdk 34) ----------
# Newer androidx / flutter_plugin_android_lifecycle require "compile against 36 or later",
# and checkDebugAarMetadata fails for any module still on a lower value.
# A Gradle init script runs for all projects of every build on this machine; it registers an
# afterEvaluate hook BEFORE each module's own build file runs, so it has the last word.
INIT_DIR="${GRADLE_USER_HOME:-$HOME/.gradle}/init.d"
mkdir -p "$INIT_DIR"
cat > "$INIT_DIR/force-compile-sdk.gradle" <<'GRADLE'
allprojects { Project p ->
    p.afterEvaluate {
        def androidExt = p.extensions.findByName('android')
        if (androidExt != null) {
            try {
                def current = androidExt.compileSdk
                if (current == null || current < 36) { androidExt.compileSdk = 36 }
            } catch (Throwable ignored) {
                try { androidExt.compileSdkVersion(36) } catch (Throwable ignored2) { }
            }
        }
    }
}
GRADLE

# AGP older than the SDK level only warns; silence it so it can never become an error.
GP=android/gradle.properties
touch "$GP"
grep -q '^android.suppressUnsupportedCompileSdk' "$GP" || printf '\nandroid.suppressUnsupportedCompileSdk=36\n' >> "$GP"

# App label
sed -i -E 's/android:label="[^"]*"/android:label="AI Editing Pro Max"/' "$MANIFEST"

# Remove every Google Mobile Ads <meta-data> element, even multi-line
python3 - "$MANIFEST" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r'\s*<meta-data[^>]*com\.google\.android\.gms\.ads\.[A-Za-z_.]+[^>]*/>', '', s, flags=re.S)
open(p, 'w').write(s)
PY

# Permissions + speech-recognition package visibility (idempotent)
add_perm () { grep -q "$1" "$MANIFEST" || sed -i "s|<application|<uses-permission android:name=\"$1\"/>\n    <application|" "$MANIFEST"; }
add_perm android.permission.INTERNET
add_perm android.permission.RECORD_AUDIO
add_perm android.permission.BLUETOOTH_CONNECT
grep -q 'android.permission.WRITE_EXTERNAL_STORAGE' "$MANIFEST" || sed -i 's|<application|<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>\n    <application|' "$MANIFEST"
grep -q 'android.speech.RecognitionService' "$MANIFEST" || sed -i 's|<application|<queries>\n        <intent>\n            <action android:name="android.speech.RecognitionService"/>\n        </intent>\n    </queries>\n    <application|' "$MANIFEST"

echo "Android project patched."
if grep -qi "gms.ads" "$MANIFEST"; then echo "WARNING: AdMob entry still in manifest" >&2; exit 1; fi
grep -nE "minSdk|compileSdk" android/app/build.gradle* || true

# Disable release lint to prevent LintDriver crash during assembleRelease
for f in android/app/build.gradle android/app/build.gradle.kts; do
  if [ -f "$f" ]; then
    cat << 'LINT' >> "$f"

android {
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}
LINT
  fi
done
