#!/bin/sh
# Writes `amber docs` for the functions the entry file re-exports between README.md's markers.
set -eu
cd "$(dirname "$0")/.."
entry=$(ls ./*.ab | head -n 1)
names=$(sed -n 's/^pub import { *\(.*\) *} from .*/\1/p' "$entry" | tr -d ' ' | tr ',' ' ')
amber docs "$entry" - | sed 's/[[:space:]]*$//' |
	awk -v names="$names" 'BEGIN { split(names, list, " "); for (i in list) wanted["## `" list[i] "`"] = 1 }
		function flush() { if (head in wanted && !(head in done)) { out = out sec; done[head] = 1 }; sec = "" }
		/^## / { flush(); head = $0; sec = "#" $0 "\n"; next }
		{ sec = sec $0 "\n" }
		END { flush(); sub(/\n+$/, "\n", out); printf "%s", out }' >docs.tmp
awk '/<!-- docs start -->/ { print; print ""; while ((getline line < "docs.tmp") > 0) print line; print ""; skip = 1; next }
	/<!-- docs end -->/ { skip = 0 } !skip' README.md >README.tmp
mv README.tmp README.md
rm docs.tmp
