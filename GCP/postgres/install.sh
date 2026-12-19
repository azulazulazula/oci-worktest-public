#!/usr/bin/env bash
set -euo pipefail

package=${1:-postgresql-17}
source_file=$(mktemp)
lists_dir=$(mktemp -d)
trap 'rm -f -- "$source_file"; rm -r -- "$lists_dir"' EXIT

printf 'deb [trusted=yes] file:%s ./\n' "$PWD" > "$source_file"
options=(
  -o "Dir::Etc::sourcelist=$source_file"
  -o Dir::Etc::sourceparts=-
  -o "Dir::State::lists=$lists_dir"
  -o APT::Sandbox::User=root
)
export DEBIAN_FRONTEND=noninteractive
apt-get "${options[@]}" update
apt-get "${options[@]}" -y --no-install-recommends \
  -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold \
  install "$package"
