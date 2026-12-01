
# Force compileSdk 36 across app and all subprojects
for f in android/app/build.gradle android/app/build.gradle.kts; do
  if [ -f "$f" ]; then
    sed -i 's/compileSdk[[:space:]]*=[[:space:]]*flutter\.compileSdkVersion/compileSdk = 36/g' "$f"
    sed -i 's/compileSdkVersion[[:space:]]*flutter\.compileSdkVersion/compileSdkVersion 36/g' "$f"
  fi
done

if [ -f "android/build.gradle.kts" ]; then
  cat << 'KTS' >> android/build.gradle.kts

gradle.projectsEvaluated {
    subprojects {
        extensions.findByName("android")?.let { ext ->
            ext.javaClass.methods.firstOrNull { it.name == "setCompileSdkVersion" && it.parameterTypes.size == 1 && it.parameterTypes[0] == Int::class.javaPrimitiveType }?.invoke(ext, 36)
        }
    }
}
KTS
fi
