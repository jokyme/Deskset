#!/bin/bash
set -euo pipefail

# Classify a Deskset release tag or version into stable vs preview channel.
# Outputs key=value pairs suitable for shell evaluation or $GITHUB_OUTPUT.
#
# Usage:
#   bash scripts/release-channel.sh <tag-or-version>
#   bash scripts/release-channel.sh --check-publish-event <draft:true|false> <prerelease:true|false> <tag>

validate_core_number() {
    local part="$1"
    [[ "$part" =~ ^(0|[1-9][0-9]*)$ ]]
}

validate_prerelease() {
    local pre="$1"
    [[ -n "$pre" ]] || return 1
    local IFS='.'
    local parts=()
    read -r -a parts <<< "$pre"
    for part in "${parts[@]}"; do
        [[ -n "$part" ]] || return 1
        [[ "$part" =~ ^[0-9A-Za-z-]+$ ]] || return 1
        if [[ "$part" =~ ^[0-9]+$ ]]; then
            validate_core_number "$part" || return 1
        fi
    done
    return 0
}

classify() {
    local raw="$1"
    local version="${raw#v}"
    if [[ -z "$version" || "$version" == *"+"* ]]; then
        echo "Invalid release version: $raw" >&2
        return 1
    fi

    local core="$version"
    local prerelease=""
    local has_prerelease="false"
    if [[ "$version" == *-* ]]; then
        core="${version%%-*}"
        prerelease="${version#*-}"
        has_prerelease="true"
    fi

    local IFS='.'
    local nums=()
    read -r -a nums <<< "$core"
    if [[ "${#nums[@]}" -ne 3 ]]; then
        echo "Release version must have MAJOR.MINOR.PATCH: $raw" >&2
        return 1
    fi
    for num in "${nums[@]}"; do
        if ! validate_core_number "$num"; then
            echo "Invalid numeric component '$num' in release version: $raw" >&2
            return 1
        fi
    done

    local channel="stable"
    local is_prerelease="false"
    local allow_readme_stable_links="true"
    local allow_downstream_sync="true"
    if [[ "$has_prerelease" == "true" ]]; then
        if ! validate_prerelease "$prerelease"; then
            echo "Invalid prerelease identifier '$prerelease' in release version: $raw" >&2
            return 1
        fi
        channel="preview"
        is_prerelease="true"
        allow_readme_stable_links="false"
        allow_downstream_sync="false"
    fi

    printf 'tag=v%s\n' "$version"
    printf 'version=%s\n' "$version"
    printf 'channel=%s\n' "$channel"
    printf 'is_prerelease=%s\n' "$is_prerelease"
    printf 'allow_readme_stable_links=%s\n' "$allow_readme_stable_links"
    printf 'allow_downstream_sync=%s\n' "$allow_downstream_sync"
}

if [[ "${1:-}" == "--check-publish-event" ]]; then
    if [[ "$#" -ne 4 ]]; then
        echo "Usage: $0 --check-publish-event <draft:true|false> <prerelease:true|false> <tag>" >&2
        exit 2
    fi
    draft="$2"
    gh_prerelease="$3"
    tag="$4"
    classified="$(classify "$tag")"
    channel="$(printf '%s\n' "$classified" | awk -F= '$1=="channel"{print $2}')"
    if [[ "$draft" == "false" && "$gh_prerelease" == "false" && "$channel" == "stable" ]]; then
        printf '%s\n' "$classified"
        printf 'eligible_for_stable_publish=true\n'
    else
        printf '%s\n' "$classified"
        printf 'eligible_for_stable_publish=false\n'
    fi
    exit 0
fi

if [[ "$#" -ne 1 ]]; then
    echo "Usage: $0 <tag-or-version>" >&2
    exit 2
fi

classify "$1"
