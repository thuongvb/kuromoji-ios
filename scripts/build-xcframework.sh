#!/bin/bash
#
# Builds Kuromoji.xcframework and KuromojiIPADIC.xcframework for iOS devices,
# the iOS Simulator and macOS.
#
# Adding this repository as a Swift Package is the simpler integration path and
# needs none of this. Use the XCFramework when you want a prebuilt binary to
# drop into a project that does not use SwiftPM.
#
# Note on resources: an XCFramework carries code, not resource bundles, so the
# compiled dictionary is not included. Add the contents of
# Sources/KuromojiIPADIC/IPADICDictionary to your app target as a folder
# reference and load it with
#
#     let url = Bundle.main.url(forResource: "IPADICDictionary", withExtension: nil)!
#     let tokenizer = try IPADICTokenizer(dictionary: .directory(url))
#
set -euo pipefail

PACKAGE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${PACKAGE_ROOT}/.build/xcframework"
OUTPUT_DIR="${1:-${PACKAGE_ROOT}/build}"

SCHEMES=("Kuromoji" "KuromojiIPADIC")
SLOT_NAMES=("ios" "iossimulator" "macos")
SLOT_DESTINATIONS=(
    "generic/platform=iOS"
    "generic/platform=iOS Simulator"
    "generic/platform=macOS"
)
SLOT_CONFIGURATIONS=("Release-iphoneos" "Release-iphonesimulator" "Release")

rm -rf "${BUILD_DIR}"
mkdir -p "${BUILD_DIR}" "${OUTPUT_DIR}"

cd "${PACKAGE_ROOT}"

for scheme in "${SCHEMES[@]}"; do
    create_args=()

    for index in "${!SLOT_NAMES[@]}"; do
        slot="${SLOT_NAMES[$index]}"
        destination="${SLOT_DESTINATIONS[$index]}"
        configuration="${SLOT_CONFIGURATIONS[$index]}"

        archive="${BUILD_DIR}/${scheme}-${slot}.xcarchive"
        derived="${BUILD_DIR}/DerivedData-${slot}"
        slot_dir="${BUILD_DIR}/slots/${scheme}/${slot}"

        echo "==> Archiving ${scheme} for ${destination}"
        xcodebuild archive \
            -scheme "${scheme}" \
            -destination "${destination}" \
            -archivePath "${archive}" \
            -derivedDataPath "${derived}" \
            SKIP_INSTALL=NO \
            BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
            > "${BUILD_DIR}/${scheme}-${slot}.log" 2>&1 \
            || { tail -30 "${BUILD_DIR}/${scheme}-${slot}.log"; exit 1; }

        mkdir -p "${slot_dir}/Headers"

        # SwiftPM archives emit object files rather than a library; bundle them
        # and every module they depend on into one static archive.
        objects=()
        while IFS= read -r object; do
            objects+=("${object}")
        done < <(find "${archive}/Products" -name '*.o' | sort)

        if [ ${#objects[@]} -eq 0 ]; then
            echo "No object files found in ${archive}" >&2
            exit 1
        fi

        libtool -static -o "${slot_dir}/lib${scheme}.a" "${objects[@]}"

        # A Swift static library carries its .swiftmodule inside the headers
        # directory of the XCFramework slot.
        products="${derived}/Build/Intermediates.noindex/ArchiveIntermediates/${scheme}/BuildProductsPath/${configuration}"
        find "${products}" -maxdepth 1 -name '*.swiftmodule' -exec cp -R {} "${slot_dir}/Headers/" \;
        find "${products}" -maxdepth 1 -name '*-Swift.h' -exec cp {} "${slot_dir}/Headers/" \;

        create_args+=(-library "${slot_dir}/lib${scheme}.a" -headers "${slot_dir}/Headers")
    done

    echo "==> Assembling ${scheme}.xcframework"
    rm -rf "${OUTPUT_DIR}/${scheme}.xcframework"
    xcodebuild -create-xcframework "${create_args[@]}" \
        -output "${OUTPUT_DIR}/${scheme}.xcframework"
done

echo
echo "==> Done:"
ls -d "${OUTPUT_DIR}"/*.xcframework
