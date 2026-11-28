#!/usr/bin/env bash
# upload.sh must not mistake aimodelsfs.zst for the base image.
#
# The AI models are a layer beside flatpakfs/snapfs, embedded in the ISO, not
# a bootable base image. Alphabetically `aimodelsfs.zst` sorts before
# `shanios-*.zst`, so a loop that excludes only the two older layers picks the
# AI layer as "base image": the immutability check then dies on it and the
# remote verification checks the wrong file. This keeps all ten exclusions in
# place and proves the guard can fail when one is removed.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/scripts/upload.sh"
[[ -f "$SRC" ]] || { echo "FAIL: no $SRC" >&2; exit 1; }

pass_n=0 fail_n=0
ok() { printf 'ok   %s\n' "$1"; pass_n=$((pass_n + 1)); }
no() { printf 'FAIL %s -- %s\n' "$1" "$2"; fail_n=$((fail_n + 1)); }

# Every site that filters flatpak/snap must filter the AI layer too.
guard() {
  local f="$1" p
  for p in \
    '*flatpakfs.zst || "$f" == *snapfs.zst || "$f" == *aimodelsfs.zst' \
    '--exclude="flatpakfs.zst" --exclude="snapfs.zst" --exclude="aimodelsfs.zst"' \
    '*flatpakfs.zst.asc || "$f" == *snapfs.zst.asc || "$f" == *aimodelsfs.zst.asc' \
    '--exclude="flatpakfs.zst.asc" --exclude="snapfs.zst.asc" --exclude="aimodelsfs.zst.asc"' \
    '*flatpakfs.zst.sha256 || "$f" == *snapfs.zst.sha256 || "$f" == *aimodelsfs.zst.sha256' \
    '--exclude="flatpakfs.zst.sha256" --exclude="snapfs.zst.sha256" --exclude="aimodelsfs.zst.sha256"' \
    '*flatpakfs.zst.zsync || "$f" == *snapfs.zst.zsync || "$f" == *aimodelsfs.zst.zsync' \
    '--exclude="flatpakfs.zst.zsync" --exclude="snapfs.zst.zsync" --exclude="aimodelsfs.zst.zsync"' \
    '*flatpakfs.zst || "$_f" == *snapfs.zst || "$_f" == *aimodelsfs.zst'; do
    grep -qF -- "$p" "$f" || return 1
  done
  return 0
}

if guard "$SRC"; then
  ok "all nine layer filters exclude aimodelsfs"
else
  no "layer filters" "an upload path still treats the AI layer as a base image"
fi

# Negative control: the verify loop picking the first non-layer .zst is the
# sharpest failure (it silently verifies the wrong bytes). Remove just that
# exclusion and the guard must go red.
tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT
sed 's/ || "$_f" == \*aimodelsfs.zst//' "$SRC" > "$tmp"
if guard "$tmp"; then
  no "negative control" "a base-image verifier that picks aimodelsfs still passed"
else
  ok "negative control rejects a verifier that picks the AI layer"
fi

printf '\n%d ok, %d failed\n' "$pass_n" "$fail_n"
[[ "$fail_n" -eq 0 ]]
