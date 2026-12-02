#!/usr/bin/env bash
# Pre-installs Maven distributions from a mirror for Takari maven-wrapper jars, which can't download them from one:
#
#   0.2.x - 0.4.x  ignore MVNW_REPOURL and download from Central
#   0.5.x          use MVNW_REPOURL, but download a hardcoded Maven 3.6.x instead of distributionUrl
#
# Takari skips the download if the zip is already in its cache:
#
#   $MAVEN_USER_HOME/wrapper/dists/<zip name without .zip>/<md5(distributionUrl) in base 32>/<zip name>
#   e.g. ~/.m2/wrapper/dists/apache-maven-3.9.0-bin/7u41pcsb933vr4m6u83d7ofakm/apache-maven-3.9.0-bin.zip
#
# Usage: seed-takari-wrapper.sh <distributionUrl>...
#
# Environment:
#   MIRROR_URL                       Central mirror base URL, e.g. https://repo.example.com/central
#   MIRROR_USERNAME, MIRROR_PASSWORD Optional mirror credentials
#   MAVEN_USER_HOME                  Optional, defaults to ~/.m2, like Takari
set -euo pipefail

readonly BASE32_DIGITS=0123456789abcdefghijklmnopqrstuv

# Captures the artifact path, e.g. org/apache/maven/apache-maven/3.9.0/apache-maven-3.9.0-bin.zip
readonly CENTRAL_URL_RX='^https?://(repo\.maven\.apache\.org|repo1\.maven\.org)/maven2/(.+)$'

fail() {
	echo "::error::$1" >&2
	exit 1
}

md5_hex() {
	if command -v md5sum > /dev/null; then
		printf '%s' "$1" | md5sum | cut -d' ' -f1
		return
	fi

	# macOS
	md5 -q -s "$1"
}

# Takari's directory name for a distribution URL: new BigInteger(1, md5(url)).toString(32).
# Base 32 is 5 bits per digit, so no big-number arithmetic is needed: "f..." -> "1111..." -> "v...".
takari_hash() {
	local hex bits="" i nibble digits=""
	hex=$(md5_hex "$1")

	for ((i = 0; i < ${#hex}; i++)); do
		nibble=$((16#${hex:i:1}))
		bits+="$(((nibble >> 3) & 1))$(((nibble >> 2) & 1))$(((nibble >> 1) & 1))$((nibble & 1))"
	done

	# Left-pad to a multiple of 5 bits
	while ((${#bits} % 5)); do
		bits="0$bits"
	done

	for ((i = 0; i < ${#bits}; i += 5)); do
		digits+="${BASE32_DIGITS:$((2#${bits:i:5})):1}"
	done

	# BigInteger.toString drops leading zeros
	digits="${digits#"${digits%%[!0]*}"}"
	echo "${digits:-0}"
}

# Takari's cache base: MAVEN_USER_HOME, else <user.home>/.m2. On Windows, user.home is USERPROFILE.
maven_user_home() {
	if [[ -n "${MAVEN_USER_HOME:-}" ]]; then
		to_unix_path "$MAVEN_USER_HOME"
		return
	fi

	if [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]]; then
		to_unix_path "$USERPROFILE/.m2"
		return
	fi

	echo "$HOME/.m2"
}

# Git Bash on Windows: C:\Users\me -> /c/Users/me
to_unix_path() {
	if command -v cygpath > /dev/null; then
		cygpath -u "$1"
		return
	fi
	echo "$1"
}

# curl config line for the credentials, so the password doesn't show up in the process list
curl_credentials() {
	if [[ -z "${MIRROR_USERNAME:-}" ]]; then
		return
	fi

	local credentials="$MIRROR_USERNAME:${MIRROR_PASSWORD:-}"
	credentials="${credentials//\\/\\\\}"
	credentials="${credentials//\"/\\\"}"
	echo "user = \"$credentials\""
}

seed() {
	local distribution_url="$1" dists_dir="$2"

	# Drop properties file escapes, Takari hashes the unescaped URL, e.g. https\://... -> https://...
	distribution_url="${distribution_url//\\/}"

	if [[ ! "$distribution_url" =~ $CENTRAL_URL_RX ]]; then
		fail "Not a Maven Central URL: $distribution_url"
	fi
	local artifact_path="${BASH_REMATCH[2]}"

	# e.g. apache-maven-3.9.0-bin.zip -> <dists>/apache-maven-3.9.0-bin/7u41pcsb933vr4m6u83d7ofakm/apache-maven-3.9.0-bin.zip
	local zip_name="${artifact_path##*/}"
	local target_dir
	target_dir="$dists_dir/${zip_name%.zip}/$(takari_hash "$distribution_url")"
	local target="$target_dir/$zip_name"

	if [[ -f "$target" ]]; then
		echo "Already seeded: $target"
		return
	fi

	local source_url="${MIRROR_URL%/}/$artifact_path"
	echo "Seeding $target from $source_url"

	# Download to .part first, so a failed download doesn't leave a zip Takari would trust
	mkdir -p "$target_dir"
	curl_credentials | curl --config - --fail --silent --show-error --location --output "$target.part" "$source_url"
	mv "$target.part" "$target"
}

if [[ -z "${MIRROR_URL:-}" ]]; then
	fail "No mirror URL, set MIRROR_URL"
fi
if (($# == 0)); then
	fail "No distribution URLs given"
fi

dists_dir="$(maven_user_home)/wrapper/dists"
for distribution_url in "$@"; do
	seed "$distribution_url" "$dists_dir"
done
