#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/scripts/release-channel.sh"

assert_eq() {
    local actual="$1"
    local expected="$2"
    local label="$3"
    if [[ "$actual" != "$expected" ]]; then
        echo "FAIL [$label]: expected '$expected', got '$actual'" >&2
        exit 1
    fi
}

preview_out="$(bash "$SCRIPT" "v1.3.0-beta.1")"
assert_eq "$(printf '%s\n' "$preview_out" | awk -F= '$1=="tag"{print $2}')" "v1.3.0-beta.1" "preview tag"
assert_eq "$(printf '%s\n' "$preview_out" | awk -F= '$1=="version"{print $2}')" "1.3.0-beta.1" "preview version"
assert_eq "$(printf '%s\n' "$preview_out" | awk -F= '$1=="channel"{print $2}')" "preview" "preview channel"
assert_eq "$(printf '%s\n' "$preview_out" | awk -F= '$1=="is_prerelease"{print $2}')" "true" "preview is_prerelease"
assert_eq "$(printf '%s\n' "$preview_out" | awk -F= '$1=="allow_readme_stable_links"{print $2}')" "false" "preview readme links"
assert_eq "$(printf '%s\n' "$preview_out" | awk -F= '$1=="allow_downstream_sync"{print $2}')" "false" "preview downstream sync"

rc_out="$(bash "$SCRIPT" "v1.3.0-rc.1")"
assert_eq "$(printf '%s\n' "$rc_out" | awk -F= '$1=="channel"{print $2}')" "preview" "rc channel"
assert_eq "$(printf '%s\n' "$rc_out" | awk -F= '$1=="is_prerelease"{print $2}')" "true" "rc is_prerelease"

stable_out="$(bash "$SCRIPT" "v1.3.0")"
assert_eq "$(printf '%s\n' "$stable_out" | awk -F= '$1=="tag"{print $2}')" "v1.3.0" "stable tag"
assert_eq "$(printf '%s\n' "$stable_out" | awk -F= '$1=="version"{print $2}')" "1.3.0" "stable version"
assert_eq "$(printf '%s\n' "$stable_out" | awk -F= '$1=="channel"{print $2}')" "stable" "stable channel"
assert_eq "$(printf '%s\n' "$stable_out" | awk -F= '$1=="is_prerelease"{print $2}')" "false" "stable is_prerelease"
assert_eq "$(printf '%s\n' "$stable_out" | awk -F= '$1=="allow_readme_stable_links"{print $2}')" "true" "stable readme links"
assert_eq "$(printf '%s\n' "$stable_out" | awk -F= '$1=="allow_downstream_sync"{print $2}')" "true" "stable downstream sync"

# Publish event checks: drafts and prereleases must never update stable links or trigger stable sync.
draft_stable="$(bash "$SCRIPT" --check-publish-event true false v1.3.0)"
assert_eq "$(printf '%s\n' "$draft_stable" | awk -F= '$1=="eligible_for_stable_publish"{print $2}')" "false" "draft stable blocked"

pub_preview="$(bash "$SCRIPT" --check-publish-event false true v1.3.0-beta.1)"
assert_eq "$(printf '%s\n' "$pub_preview" | awk -F= '$1=="eligible_for_stable_publish"{print $2}')" "false" "published preview blocked"

mislabeled_preview="$(bash "$SCRIPT" --check-publish-event false false v1.3.0-beta.1)"
assert_eq "$(printf '%s\n' "$mislabeled_preview" | awk -F= '$1=="eligible_for_stable_publish"{print $2}')" "false" "mislabeled preview tag blocked"

pub_stable="$(bash "$SCRIPT" --check-publish-event false false v1.3.0)"
assert_eq "$(printf '%s\n' "$pub_stable" | awk -F= '$1=="eligible_for_stable_publish"{print $2}')" "true" "published stable allowed"

# Invalid versions must fail.
for bad in "v1.3" "v01.3.0" "v1.3.0-" "v1.3.0-beta.01" "v1.3.0+meta" "not-a-version"; do
    if bash "$SCRIPT" "$bad" >/dev/null 2>&1; then
        echo "FAIL [invalid version]: expected '$bad' to fail" >&2
        exit 1
    fi
done

echo "All release-channel tests passed."
