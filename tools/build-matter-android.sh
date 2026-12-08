#!/usr/bin/env bash
set -eo pipefail

cpu="$1"
abi="$2"
checkout="$3"
artifact="$4"
revision=v1.6.1.0
case "$cpu:$abi" in
    arm64:arm64-v8a|x64:x86_64) ;;
    *) echo "Unsupported CPU / ABI combination: $cpu / $abi" >&2; exit 2 ;;
esac

mkdir -p "$artifact"
artifact="$(cd "$artifact" && pwd)"
git clone --depth 1 --branch "$revision" https://github.com/project-chip/connectedhomeip.git "$checkout"
cd "$checkout"
python3 scripts/checkout_submodules.py --shallow --platform android
sed -i -e 's@https://\$_HOST/maven2/@https://$_HOST/@' -e 's@repo1.maven.org@repo.maven.apache.org/maven2@' -e 's@dist.wso2.org@maven.wso2.org/nexus/content/groups/wso2-public@' third_party/java_deps/set_up_java_deps.sh
source scripts/bootstrap.sh

target="android-$cpu-chip-tool"
scripts/build/build_examples.py --target "$target" build

libs="out/$target/lib"
mkdir -p "$artifact/libs" "$artifact/jniLibs/$abi"
for jar in CHIPController CHIPInteractionModel OnboardingPayload libMatterJson libMatterTlv CHIPClusters CHIPClusterID; do
    install -m 0644 "$libs/src/controller/java/$jar.jar" "$artifact/libs/$jar.jar"
done
install -m 0644 "$libs/src/platform/android/AndroidPlatform.jar" "$artifact/libs/AndroidPlatform.jar"
for library in libCHIPController.so libc++_shared.so; do
    install -m 0644 "$libs/jni/$abi/$library" "$artifact/jniLibs/$abi/$library"
    "$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf" -lW "$artifact/jniLibs/$abi/$library" |
        python3 -c 'import sys; sizes = [int(row.split()[-1], 16) for row in sys.stdin if row.split() and row.split()[0] == "LOAD"]; sys.exit(not sizes or min(sizes) < 16384)'
done

git rev-parse HEAD > "$artifact/CHIP_REVISION"
install -m 0644 LICENSE "$artifact/CHIP_LICENSE"
(cd "$artifact" && find libs jniLibs -type f -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
