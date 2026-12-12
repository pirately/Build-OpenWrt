#!/usr/bin/env bash
# Source after settings.ini; resolve a release tag or explicit branch.
resolve_source() {
  local refs pattern
  case "$WRT_REPO" in
    https://github.com/openwrt/openwrt|https://github.com/immortalwrt/immortalwrt) ;;
    *) echo 'Unsupported WRT_REPO' >&2; return 1;;
  esac
  if [[ "$WRT_BRANCH" == stable || "$WRT_BRANCH" =~ ^stable:[0-9]+\.[0-9]+$ ]]; then
    pattern='^v[0-9]+\.[0-9]+\.[0-9]+$'
    if [[ "$WRT_BRANCH" == stable:* ]]; then
      local series=${WRT_BRANCH#stable:}
      pattern="^v${series//./\\.}\\.[0-9]+$"
    fi
    refs=$(git ls-remote --tags --refs "$WRT_REPO") || return 1
    WRT_BRANCH=$(printf '%s\n' "$refs" | awk '{sub(/^refs\/tags\//,"",$2); print $2}' | grep -E "$pattern" | sort -V | tail -1)
    [[ -n "$WRT_BRANCH" ]] || { echo 'No stable tag found' >&2; return 1; }
  fi
  refs=$(git ls-remote "$WRT_REPO" "refs/tags/$WRT_BRANCH" "refs/tags/$WRT_BRANCH^{}" "refs/heads/$WRT_BRANCH") || return 1
  WRT_COMMIT=$(printf '%s\n' "$refs" | awk '/\^\{\}$/ {peeled=$1} /refs\/tags\// && !/\^\{\}$/ {tag=$1} /refs\/heads\// {head=$1} END {print (peeled?peeled:(tag?tag:head))}')
  [[ "$WRT_COMMIT" =~ ^[a-f0-9]{40}$ ]] || { echo 'Cannot resolve source commit' >&2; return 1; }
}
