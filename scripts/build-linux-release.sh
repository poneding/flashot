#!/usr/bin/env bash
set -euo pipefail

log_file="$(mktemp)"
temp_dir=""

cleanup() {
  rm -f -- "$log_file"
  if [[ -n "$temp_dir" ]]; then
    rm -rf -- "$temp_dir"
  fi
}

report_error() {
  status=$?
  trap - ERR
  set +e
  details="$(tail -n 30 "$log_file" 2>/dev/null | grep -v '^::notice ' | sed -e 's/%/%25/g' -e 's/\r/%0D/g' -e ':a' -e 'N' -e '$!ba' -e 's/\n/%0A/g')"
  printf '::error title=Linux AppImage build failed::%s\n' "$details" >&2
  exit "$status"
}

trap cleanup EXIT
trap report_error ERR
exec > >(tee -a "$log_file") 2>&1

target="$1"
shift
pnpm tauri "$@"
printf '::notice title=Linux AppImage build::Tauri build command completed.\n'

target_dir="$(cargo metadata --manifest-path src-tauri/Cargo.toml --no-deps --format-version 1 | jq -er '.target_directory')"
appimage_dir="$target_dir/$target/release/bundle/appimage"
shopt -s nullglob
appimages=("$appimage_dir/"*.AppImage)
if (( ${#appimages[@]} == 0 )); then
  echo "No AppImage found in $appimage_dir" >&2
  exit 1
fi
printf '::notice title=Linux AppImage build::Found %d AppImage bundle(s).\n' "${#appimages[@]}"

temp_dir="$(mktemp -d)"
cd -P "$temp_dir"

for appimage in "${appimages[@]}"; do
  mkdir -- "${appimage##*/}"
  (
    cd -- "${appimage##*/}"
    "$appimage" --appimage-extract >/dev/null
    appdir="$PWD/squashfs-root"
    printf '::notice title=Linux AppImage build::Extracted %s.\n' "${appimage##*/}"

    # Resolve links from the extracted package to catch build-time paths.
    for entry in .DirIcon Flashot.desktop; do
      path="$appdir/$entry"
      if [[ ! -f "$path" || ! -s "$path" || "$(realpath -e -- "$path")" != "$appdir/"* ]]; then
        echo "${appimage##*/}: $entry must resolve to a nonempty file inside the AppImage" >&2
        exit 1
      fi
    done
    printf '::notice title=Linux AppImage build::Validated .DirIcon and Flashot.desktop.\n'

    # Resolve dependencies on the release baseline, preferring bundled libraries.
    set +e
    dependencies="$(LC_ALL=C LD_LIBRARY_PATH="$appdir/usr/lib:$appdir/usr/lib/x86_64-linux-gnu:$appdir/lib" ldd "$appdir/usr/bin/flashot" 2>&1)"
    dependency_status=$?
    set -e
    if (( dependency_status != 0 )) || [[ "$dependencies" == *"not found"* ]]; then
      printf '%s: unresolved runtime dependencies\n%s\n' "${appimage##*/}" "$dependencies" >&2
      exit 1
    fi
    printf '::notice title=Linux AppImage build::Validated runtime dependencies for %s.\n' "${appimage##*/}"
  )
done
