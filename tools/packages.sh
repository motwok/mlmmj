#!/bin/sh
# Writes the installed Debian packages of the images to packages/mlmmj.txt and packages/web.txt.
# Usage: [IMAGES="mlmmj web"] tools/packages.sh [platform ...]   (default: linux/amd64 linux/arm64)
set -eu
cd "$(dirname "$0")/.."
[ "$#" -gt 0 ] || set -- linux/amd64 linux/arm64
mkdir -p packages

record() {
    name=$1
    dockerfile=$2
    shift 2
    out=packages/$name.txt
    tag=mlmmj-packages-$name
    : > "$out"
    for platform in "$@"; do
        docker buildx build --quiet --load --platform "$platform" -f "$dockerfile" -t "$tag" . > /dev/null
        echo "# $platform" >> "$out"
        # shellcheck disable=SC2016
        docker run --rm --platform "$platform" --entrypoint dpkg-query "$tag" \
            -W -f '${Package} ${Version}\n' | LC_ALL=C sort >> "$out"
    done
}

for image in ${IMAGES:-mlmmj web}; do
    case "$image" in
        mlmmj) record mlmmj Dockerfile "$@" ;;
        web) record web web/Dockerfile "$@" ;;
        *) echo "unknown image: $image" >&2; exit 2 ;;
    esac
done
