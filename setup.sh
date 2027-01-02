#!/bin/sh
# Create the workspace next to this repository, fetch what hakoniwa.repos lists,
# apply patches/, and link the submodules to those repositories. Needs uv.
# HAKONIWA_WS, from the environment or .env, puts it somewhere else.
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
# Repositories that are there already stay as they are. Of the others, only the
# listed commit is fetched: the whole history of nlohmann-json alone has 338 MB.
# vcs fails with both --shallow and --skip-existing, so give it only what is missing.
missing=
for name in $(sed -n 's/^  \([^ #:]*\):.*/\1/p' hakoniwa.repos); do
  # A download that was interrupted has no commit yet, and is done again
  if ! git --git-dir="$ws/src/$name/.git" rev-parse --quiet --verify HEAD >/dev/null 2>&1; then
    missing="$missing $name "
  fi
done
if [ -n "$missing" ]; then
  awk -v missing="$missing" '
    /^  [^ #]/ { name = $1; sub(/:$/, "", name); use = index(missing, " " name " ") }
    /^[^ ]/ || use' hakoniwa.repos |
    uvx --from vcs2l vcs import --shallow "$ws/src"
fi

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

# The repositories record others as submodules, often in older versions. Each of
# these folders becomes a link to the one copy that hakoniwa.repos lists.
link() {
  repo="$ws/src/$1" path="$2" target="$3"
  if [ ! -d "$ws/src/$target" ]; then
    echo "$ws/src/$target not found: is it in hakoniwa.repos?" >&2
    exit 1
  fi
  # Relative, because the workspace has another path in the container
  to="$(realpath --relative-to="$(dirname "$repo/$path")" "$ws/src/$target")"
  if [ "$(readlink "$repo/$path" || true)" = "$to" ]; then
    return  # It is there already
  fi
  if [ -L "$repo/$path" ] || { [ -e "$repo/$path" ] && [ ! -d "$repo/$path" ]; }; then
    echo "$repo/$path is in the way of a link to $to" >&2
    exit 1
  fi
  if [ -n "$(ls -A "$repo/$path" 2>/dev/null)" ]; then
    # A submodule of an earlier setup.sh. Keep it if it holds work of the user.
    if ! work="$(local_work "$repo" "$path")" || [ -n "$work" ]; then
      echo "$repo/$path may have changes of yours. Save them, empty the folder, and run this again." >&2
      echo "$work" >&2
      exit 1
    fi
    git -C "$repo" submodule --quiet deinit --force "$path"
  fi
  if [ -d "$repo/$path" ]; then
    rmdir "$repo/$path"
  fi
  ln -s "$to" "$repo/$path"
  # Without it, "git status" fails at the link
  git -C "$repo" update-index --skip-worktree "$path"
  echo "linked $1/$path to $target"
}

# Print what would be lost with a submodule: changes, other commits, stashes
local_work() {
  [ -e "$1/$2/.git" ] || { echo 'not a Git repository'; return; }
  git -C "$1" status --porcelain --ignore-submodules=none -- "$2" || return
  commits='git stash list && git log --oneline --branches --not --remotes'
  (cd "$1/$2" && eval "$commits") || return
  git -C "$1/$2" submodule --quiet foreach --recursive "$commits"
}

link hakoniwa-core-pro hakoniwa-core-cpp hakoniwa-core-cpp
link hakoniwa-core-pro hakoniwa-pdu-registry hakoniwa-pdu-registry
link hakoniwa-godot third_party/godot-cpp godot-cpp
link hakoniwa-godot third_party/hakoniwa-core-pro hakoniwa-core-pro
link hakoniwa-godot third_party/hakoniwa-pdu-endpoint hakoniwa-pdu-endpoint
link hakoniwa-mujoco-robots thirdparty/nolman nlohmann-json
link hakoniwa-mujoco-robots thirdparty/hakoniwa-core-pro hakoniwa-core-pro
link hakoniwa-mujoco-robots thirdparty/hakoniwa-pdu-endpoint hakoniwa-pdu-endpoint
link hakoniwa-mujoco-robots thirdparty/hakoniwa-mbody-registry hakoniwa-mbody-registry
