name: APK
on:
  push:
    branches: [main]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: 21
      - uses: actions/setup-go@v5
        with:
          go-version-file: tools/fwprep/go.mod
      - name: Setup NDK & Tools
        run: |
          SDK="$ANDROID_HOME/cmdline-tools/latest/bin"
          yes | "$SDK/sdkmanager" "ndk;29.0.14206865"
          NDK="$ANDROID_HOME/ndk/29.0.14206865"
          echo "ANDROID_NDK=$NDK" >> "$GITHUB_ENV"
          sudo apt-get update
          sudo apt-get install -y ninja-build unzip zip
      - name: Fetch official release APK
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          gh release download -R tiann/iDroid \
            -p "*.apk" -O up.apk
          mkdir -p up_dir build
          unzip -q up.apk -d up_dir
          cp -r up_dir/assets/* build/ || true
      - name: Build Host & APK
        run: |
          scripts/build.sh
          scripts/build-apk.sh
      - name: Inject GPU libs & re-sign
        run: |
          mkdir -p apk_work
          unzip -q build/apk/idroid.apk -d apk_work
          mkdir -p apk_work/lib/arm64-v8a
          cp -n up_dir/lib/arm64-v8a/*.so \
            apk_work/lib/arm64-v8a/ || true
          rm -rf apk_work/META-INF
          (cd apk_work && zip -qr0 ../raw.apk .)
          BT=$(ls -d "$ANDROID_HOME"/build-tools/* | tail -n1)
          "$BT/zipalign" -f -p 4 raw.apk aligned.apk
          keytool -genkeypair -v -keystore debug.keystore \
            -storepass android -alias androiddebugkey \
            -keypass android -keyalg RSA -keysize 2048 \
            -validity 10000 -dname "CN=Android Debug"
          "$BT/apksigner" sign --ks debug.keystore \
            --ks-pass pass:android \
            --out build/apk/idroid.apk aligned.apk
      - uses: actions/upload-artifact@v4
        with:
          name: idroid-exynos2200-fast
          path: build/apk/*.apk
