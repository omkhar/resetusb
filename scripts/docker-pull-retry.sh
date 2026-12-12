#!/usr/bin/env bash

set -euo pipefail

# Pull one container image with a bounded retry for transient registry
# errors.
#
# docker run pulls a missing image one time and does not retry. On
# 2026-12-12 Docker Hub sent "502 Bad Gateway" for the pinned Fedora
# rawhide manifest, and the weekly deep validation failed in its last
# package test. The same digest pulled correctly some hours later.
#
# Callers run this script before docker run. The callers pass images that
# are pinned by sha256 digest, so a retry cannot change the image. When
# the image is already present, the script does not contact the registry.
#
# Usage: docker-pull-retry.sh [--platform=PLATFORM] IMAGE

attempts="${DOCKER_PULL_RETRY_ATTEMPTS:-5}"
platform_args=()

if [[ $# -eq 2 && "$1" == --platform=?* ]]; then
	platform_args=("$1")
	shift
fi

if [[ $# -ne 1 || -z "$1" || "$1" == -* ]]; then
	echo "Usage: $0 [--platform=PLATFORM] IMAGE" >&2
	exit 1
fi

image="$1"

if [[ ! "${attempts}" =~ ^[1-9][0-9]*$ ]]; then
	echo "DOCKER_PULL_RETRY_ATTEMPTS must be a positive integer" >&2
	exit 1
fi

if docker image inspect "${image}" >/dev/null 2>&1; then
	exit 0
fi

attempt=1
while true; do
	rc=0
	# The expansion form keeps an empty array valid under set -u in Bash 3.2.
	docker pull --quiet ${platform_args[@]+"${platform_args[@]}"} "${image}" >/dev/null ||
		rc=$?

	if [[ "${rc}" -eq 0 ]]; then
		exit 0
	fi

	if [[ "${attempt}" -ge "${attempts}" ]]; then
		echo "docker pull ${image} failed with status ${rc} after ${attempt} attempts" >&2
		exit "${rc}"
	fi

	delay=$((attempt * 15))
	echo "docker pull ${image} failed with status ${rc} (attempt ${attempt} of ${attempts}); retry in ${delay}s" >&2
	sleep "${delay}"
	attempt=$((attempt + 1))
done
