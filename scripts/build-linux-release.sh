#!/usr/bin/env bash
set -euo pipefail

target="$1"
shift
pnpm tauri "$@"

target_dir="$(cargo metadata --manifest-path src-tauri/Cargo.toml --no-deps --format-version 1 | jq -er '.target_directory')"
appimage_dir="$target_dir/$target/release/bundle/appimage"
shopt -s nullglob
appimages=("$appimage_dir/"*.AppImage)
if (( ${#appimages[@]} == 0 )); then
  echo "No AppImage found in $appimage_dir" >&2
  exit 1
fi

temp_dir="$(mktemp -d)"
trap 'rm -rf -- "$temp_dir"' EXIT
cd -P "$temp_dir"

for appimage in "${appimages[@]}"; do
  mkdir -- "${appimage##*/}"
  (
    cd -- "${appimage##*/}"
    "$appimage" --appimage-extract >/dev/null
    appdir="$PWD/squashfs-root"

    # Resolve links from the extracted package to catch build-time paths.
    for entry in .DirIcon Flashot.desktop; do
      path="$appdir/$entry"
      if [[ ! -f "$path" || ! -s "$path" || "$(realpath -e -- "$path")" != "$appdir/"* ]]; then
        echo "${appimage##*/}: $entry must resolve to a nonempty file inside the AppImage" >&2
        exit 1
      fi
    done

    # Resolve dependencies on the release baseline, preferring bundled libraries.
    if ! dependencies="$(LC_ALL=C LD_LIBRARY_PATH="$appdir/usr/lib" ldd "$appdir/usr/bin/flashot" 2>&1)" ||
      [[ "$dependencies" == *"not found"* ]]; then
      printf '%s: unresolved runtime dependencies\n%s\n' "${appimage##*/}" "$dependencies" >&2
      exit 1
    fi
    echo "Verified AppImage metadata and runtime dependencies in ${appimage##*/}"
  )
done
