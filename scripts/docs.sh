#!/bin/sh
# Puts the `amber docs` of the public functions into README.md, between the docs markers.
set -eu
cd "$(dirname "$0")/.."
entry=$(ls ./*.ab | head -n 1)
amber docs "$entry" - | sed 's/[[:space:]]*$//' |
	awk 'function flush() { if (sec ~ /\npub fun /) out = out sec; sec = "" }
		/^## / { flush(); sec = "#" $0 "\n"; next }
		{ sec = sec $0 "\n" }
		END { flush(); sub(/\n+$/, "\n", out); printf "%s", out }' >docs.tmp
awk '/<!-- docs start -->/ { print; print ""; while ((getline line < "docs.tmp") > 0) print line; print ""; skip = 1; next }
	/<!-- docs end -->/ { skip = 0 } !skip' README.md >README.tmp
mv README.tmp README.md
rm docs.tmp
