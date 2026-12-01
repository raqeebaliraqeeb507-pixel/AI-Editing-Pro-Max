

# Force compileSdk 36 across app and all subprojects
for f in android/app/build.gradle android/app/build.gradle.kts; do
  if [ -f "$f" ]; then
    sed -i 's/compileSdk[[:space:]]*=[[:space:]]*flutter\.compileSdkVersion/compileSdk = 36/g' "$f"
    sed -i 's/compileSdkVersion[[:space:]]*flutter\.compileSdkVersion/compileSdkVersion 36/g' "$f"
  fi
done

if [ -f "android/settings.gradle.kts" ]; then
  cat << 'KTS' >> android/settings.gradle.kts

gradle.beforeProject {
    afterEvaluate {
        extensions.findByName("android")?.let { ext ->
            val m = ext.javaClass.methods.firstOrNull { it.name == "setCompileSdkVersion" && it.parameterTypes.size == 1 && it.parameterTypes[0] == Int::class.javaPrimitiveType }
            m?.invoke(ext, 36)
        }
    }
}
KTS
fi
