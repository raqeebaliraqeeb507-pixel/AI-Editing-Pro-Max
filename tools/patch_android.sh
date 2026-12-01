#!/usr/bin/env bash
# Run after `flutter create` has generated android/. Safe to run repeatedly.
# Also CLEANS any leftover AdMob entries if you committed your own android/ folder.
set -euo pipefail
MANIFEST=android/app/src/main/AndroidManifest.xml

# 1) minSdk 24 (ffmpeg-kit needs 24+). Handles Kotlin-DSL and Groovy templates.
for f in android/app/build.gradle.kts android/app/build.gradle; do
  [ -f "$f" ] || continue
  sed -i -E 's/minSdk\s*=\s*flutter\.minSdkVersion/minSdk = 24/; s/minSdkVersion\s+flutter\.minSdkVersion/minSdkVersion 24/' "$f"
  sed -i '/play-services-ads/d' "$f"          # remove AdMob SDK dependency lines, if any
done

# 2) App label
sed -i -E 's/android:label="[^"]*"/android:label="AI Editing Pro Max"/' "$MANIFEST"

# 3) Remove every Google Mobile Ads <meta-data> element (APPLICATION_ID etc.), even multi-line
python3 - "$MANIFEST" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r'\s*<meta-data[^>]*com\.google\.android\.gms\.ads\.[A-Za-z_.]+[^>]*/>', '', s, flags=re.S)
open(p, 'w').write(s)
PY

# 4) Permissions + speech-recognition package visibility (idempotent)
add_perm () { grep -q "$1" "$MANIFEST" || sed -i "s|<application|<uses-permission android:name=\"$1\"/>\n    <application|" "$MANIFEST"; }
add_perm android.permission.INTERNET
add_perm android.permission.RECORD_AUDIO
add_perm android.permission.BLUETOOTH_CONNECT
grep -q 'android.permission.WRITE_EXTERNAL_STORAGE' "$MANIFEST" || sed -i 's|<application|<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>\n    <application|' "$MANIFEST"
grep -q 'android.speech.RecognitionService' "$MANIFEST" || sed -i 's|<application|<queries>\n        <intent>\n            <action android:name="android.speech.RecognitionService"/>\n        </intent>\n    </queries>\n    <application|' "$MANIFEST"

echo "Android project patched."
if grep -qi "gms.ads" "$MANIFEST"; then echo "WARNING: AdMob entry still in manifest" >&2; exit 1; fi
grep -n "minSdk" android/app/build.gradle* || true

# Force compileSdk 36 across app and all subprojects (fixes file_picker AAR error)
for f in android/app/build.gradle android/app/build.gradle.kts; do
  if [ -f "$f" ]; then
    sed -i 's/compileSdk[[:space:]]*=[[:space:]]*flutter\.compileSdkVersion/compileSdk = 36/g' "$f"
    sed -i 's/compileSdkVersion[[:space:]]*flutter\.compileSdkVersion/compileSdkVersion 36/g' "$f"
  fi
done

if [ -f "android/build.gradle" ]; then
  cat << 'GRADLE' >> android/build.gradle
subprojects {
    afterEvaluate { project ->
        if (project.hasProperty('android')) {
            project.android {
                compileSdkVersion 36
            }
        }
    }
}
GRADLE
fi

if [ -f "android/build.gradle.kts" ]; then
  cat << 'KTS' >> android/build.gradle.kts
subprojects {
    afterEvaluate {
        if (extensions.findByName("android") != null) {
            configure<com.android.build.gradle.BaseExtension> {
                compileSdkVersion(36)
            }
        }
    }
}
KTS
fi
