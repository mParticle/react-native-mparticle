#!/bin/bash
# Installs the sample app's dependencies from its committed yarn.lock and fails if any other entry has to change.
# The packed library's hash changes with every build, so only its own entry is dropped and resolved again.
# Usage: scripts/sample-install.sh [yarn install options], after yarn dev:pack
set -euo pipefail

cd "$(dirname "$0")/../sample"

without_library() {
	awk '/^"?react-native-mparticle@file:/ { skip = 1; next } skip && /^$/ { skip = 0; next } !skip' "$1"
}

committed="$(mktemp)"
resolved="$(mktemp)"
trap 'rm -f "${committed}" "${resolved}"' EXIT
without_library yarn.lock >"${committed}"
cp "${committed}" yarn.lock
yarn install "$@"

without_library yarn.lock >"${resolved}"
if ! diff -u "${committed}" "${resolved}"; then
	echo "sample/yarn.lock does not match sample/package.json." >&2
	echo "Run yarn dev:pack in the repository root, then yarn install in sample/, and commit sample/yarn.lock." >&2
	exit 1
fi
