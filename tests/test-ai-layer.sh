#!/usr/bin/env bash
# test-ai-layer.sh - AI models are a separate layer, not part of the base image.
#
# The base image used to fetch the same 1.9 GB of GGUF files that
# build-ai-models-image.sh publishes as aimodelsfs.zst. That duplicated them in
# every base and again in every full build's AI layer. This test keeps the two
# jobs separate: the base downloads nothing, the layer downloads the pinned
# brain and vision projector into /var/lib/shani-chronoa.
set -uo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
fail=0; checked=0
no() { echo "FAIL $*"; fail=1; }
ok() { echo "PASS $*"; checked=$((checked + 1)); }

base="$here/scripts/build-base-image.sh"
layer="$here/scripts/build-ai-models-image.sh"
list="$here/image_profiles/shared/ai-models.txt"

# Returns 0 only when the base has no model download and points to the layer.
check_base() {
  local file="$1"
  grep -qE 'Qwen3\.5-2B-Q4_K_M\.gguf|mmproj-F16\.gguf|huggingface\.co' "$file" && return 1
  grep -q 'build-ai-models-image.sh' "$file" || return 1
  return 0
}

if check_base "$base"; then
  ok "base image has no AI model download and names the AI layer script"
else
  no "base image bakes AI models in, or does not name the AI layer script"
fi

grep -q 'qwen3.5-2b)' "$layer" && ok "layer knows the qwen3.5-2b model" \
  || no "layer has no qwen3.5-2b case"
for f in Qwen3.5-2B-Q4_K_M.gguf mmproj-F16.gguf; do
  grep -q "$f" "$layer" && ok "layer fetches $f" || no "layer does not fetch $f"
done
grep -q '/var/lib/shani-chronoa' "$layer" && ok "layer mounts under /var/lib/shani-chronoa" \
  || no "layer does not use the persistent Chronoa path"
grep -qx 'qwen3.5-2b' "$list" && ok "shared model list selects qwen3.5-2b" \
  || no "shared model list is empty or changed"

# Negative control: a base that bakes models must be rejected.
tmp="$(mktemp)"
cp "$base" "$tmp"
printf '\nQwen3.5-2B-Q4_K_M.gguf\n' >> "$tmp"
if check_base "$tmp"; then
  no "negative control passed a base with models baked in"
else
  ok "negative control rejects a base with models baked in"
fi
rm -f "$tmp"

echo "checked=$checked"
exit "$fail"
