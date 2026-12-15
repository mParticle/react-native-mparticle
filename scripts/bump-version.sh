#!/bin/sh
# Writes a release version into every file that carries it. Run from the repository root:
#
#   scripts/bump-version.sh <version> [patch|minor|major]
#
# Both release paths run it: the monorepo release tooling and .github/workflows/release-draft.yml. Each then updates
# CHANGELOG.md and opens the release pull request. The bump type is accepted for a common interface and not needed
# here. Works with GNU and BSD sed, without Node.
set -eu

usage() {
	echo "usage: $0 <version> [patch|minor|major], where <version> is like 1.2.3" >&2
	exit 2
}

fail() {
	echo "$0: $1" >&2
	exit 1
}

VERSION="${1-}"
# Anything but digits and dots (a newline included) is refused before any file is touched.
case "${VERSION}" in
"" | *[!0-9.]*) usage ;;
*) ;;
esac
printf '%s' "${VERSION}" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' || usage

case "${2-}" in
"" | patch | minor | major) ;;
*) usage ;;
esac

if [ ! -f VERSION ] || [ ! -f package.json ]; then
	fail "run from the repository root (VERSION and package.json required)"
fi

# sed -i differs between GNU and BSD sed, so package.json is rewritten through a temporary copy, removed on failure.
tmp="package.json.bump.$$"
if ! sed -e "s/^  \"version\": \"[^\"]*\",$/  \"version\": \"${VERSION}\",/" package.json >"${tmp}"; then
	rm -f "${tmp}"
	exit 1
fi
if ! grep -q "^  \"version\": \"${VERSION}\",$" "${tmp}"; then
	rm -f "${tmp}"
	fail "could not set the version in package.json"
fi
mv "${tmp}" package.json

ROKT_BRIDGE=ios/RNMParticle/RNMPRokt.mm
tmp="${ROKT_BRIDGE}.bump.$$"
if ! sed -e "s/^static NSString \*const RNMParticleWrapperSdkVersion = @\"[^\"]*\";\$/static NSString *const RNMParticleWrapperSdkVersion = @\"${VERSION}\";/" "${ROKT_BRIDGE}" >"${tmp}"; then
	rm -f "${tmp}"
	exit 1
fi
if ! grep -q "^static NSString \*const RNMParticleWrapperSdkVersion = @\"${VERSION}\";\$" "${tmp}"; then
	rm -f "${tmp}"
	fail "could not set RNMParticleWrapperSdkVersion in ${ROKT_BRIDGE}"
fi
mv "${tmp}" "${ROKT_BRIDGE}"

# VERSION last: it is the file that starts a release, so it changes only once everything else has.
printf '%s\n' "${VERSION}" >VERSION
