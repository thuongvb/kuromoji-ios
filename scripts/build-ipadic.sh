#!/bin/bash
#
# Downloads the IPADIC source dictionary and compiles it into the binary form
# the Kuromoji iOS runtime reads.
#
# This replaces the `mvn package` step of the Java project; no JDK or Maven is
# involved. Run it once -- the output is ~50 MB and is not checked in.
#
set -euo pipefail

PACKAGE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

DICT_NAME="mecab-ipadic-2.7.0-20070801"
DICT_ARCHIVE="${DICT_NAME}.tar.gz"
DICT_URL="http://atilika.com/releases/mecab-ipadic/${DICT_ARCHIVE}"
DICT_ENCODING="euc-jp"

WORK_DIR="${PACKAGE_ROOT}/.dictionary"
SOURCE_DIR="${WORK_DIR}/${DICT_NAME}"
OUTPUT_DIR="${1:-${PACKAGE_ROOT}/Sources/KuromojiIPADIC/IPADICDictionary}"

echo "==> Source dictionary: ${DICT_NAME}"
echo "==> Output:            ${OUTPUT_DIR}"
echo

if [ ! -d "${SOURCE_DIR}" ]; then
    mkdir -p "${WORK_DIR}"

    if [ ! -f "${WORK_DIR}/${DICT_ARCHIVE}" ]; then
        echo "==> Downloading ${DICT_URL} (~50 MB)"
        curl --fail --location --progress-bar \
             --output "${WORK_DIR}/${DICT_ARCHIVE}" "${DICT_URL}"
    fi

    echo "==> Unpacking"
    tar -xzf "${WORK_DIR}/${DICT_ARCHIVE}" -C "${WORK_DIR}"
else
    echo "==> Reusing unpacked sources in ${SOURCE_DIR}"
fi

echo "==> Building the compiler"
swift build --package-path "${PACKAGE_ROOT}" -c release --product kuromoji-build

echo "==> Compiling the dictionary (this takes a few minutes)"
mkdir -p "${OUTPUT_DIR}"
"$(swift build --package-path "${PACKAGE_ROOT}" -c release --show-bin-path)/kuromoji-build" \
    "${SOURCE_DIR}" "${OUTPUT_DIR}" "${DICT_ENCODING}"

echo
echo "==> Done. Files written:"
ls -lh "${OUTPUT_DIR}" | grep -v '^total'
