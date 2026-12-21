#!/bin/sh
# Regenerates src/<name>_awk.ab from each src/<name>.awk, dropping comment lines.
set -eu
cd "$(dirname "$0")/.."
for file in src/*.awk; do
	name=$(basename "$file" .awk)
	{
		printf '%s\n' "// Generated from src/$name.awk by scripts/embed-awk.sh. Do not edit."
		printf 'pub const %s_awk = "' "$name"
		sed -e '/^[[:space:]]*#/d' -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/{/\\{/g' "$file"
		printf '"\n'
	} >"src/${name}_awk.ab"
done
