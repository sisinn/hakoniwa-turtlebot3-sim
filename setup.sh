#!/bin/sh
# Create the workspace next to this repository, fetch what hakoniwa.repos lists,
# and apply patches/. Needs uv. HAKONIWA_WS, from the environment or .env, puts
# it somewhere else.
set -eu
cd "$(dirname "$(readlink -f "$0")")"
if ! command -v uvx >/dev/null; then
  echo 'uvx not found: install uv (see the README), then open a new terminal' >&2
  exit 1
fi
if [ -z "${HAKONIWA_WS:-}" ] && [ -f .env ]; then
  HAKONIWA_WS="$(sed -n 's/^HAKONIWA_WS=//p' .env | tail -n 1)"
fi
ws="${HAKONIWA_WS:-../hakoniwa_ws}"
# compose.yaml mounts src/tb3_demo on this folder, which stays empty here.
# Without it, Docker would create it as root.
mkdir -p "$ws/src/demo/tb3_demo"
# Repositories that are there already stay as they are
uvx --from vcs2l vcs import --skip-existing --input hakoniwa.repos "$ws/src"

# Our changes to the repositories, one file for each: patches/<repository>.patch
for patch in patches/*.patch; do
  repo="$ws/src/$(basename "$patch" .patch)"
  if git -C "$repo" apply --reverse --check "$PWD/$patch" 2>/dev/null; then
    continue  # It is there already
  fi
  if ! git -C "$repo" apply "$PWD/$patch"; then
    echo "cannot apply $patch to $repo: is it another version, or does it have an older patch?" >&2
    exit 1
  fi
  echo "applied $patch"
done

# Only the submodules that the build needs. The others are older copies of the
# repositories above. A submodule that is there already stays as it is.
submodules() {
  repo="$1"
  shift
  for path in "$@"; do
    if [ -z "$(ls -A "$ws/src/$repo/$path")" ]; then
      git -C "$ws/src/$repo" submodule update --init --depth 1 "$path"
    fi
  done
}
submodules hakoniwa-core-pro hakoniwa-core-cpp hakoniwa-pdu-registry
submodules hakoniwa-mujoco-robots thirdparty/nolman
submodules hakoniwa-godot third_party/godot-cpp third_party/hakoniwa-core-pro
# The Godot codecs are generated from the registry that hakoniwa-godot records
submodules hakoniwa-godot/third_party/hakoniwa-core-pro hakoniwa-pdu-registry
