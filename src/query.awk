# Answers one query on an index from src/parse.awk, read from stdin, about ENVIRON["HCL_PATH"].
# Modes: type, get, len, labels, blocks (of ENVIRON["HCL_TYPE"], or all), keys, items, values,
# span and decode. Lists of values come one per line, escaped as in the index.
# Exits 1 if the path is missing and 4 if its value has the wrong kind.
BEGIN {
    FS = "\t"
    p = ENVIRON["HCL_PATH"]
    want = ENVIRON["HCL_TYPE"]
    found = 0
    if (p == "") kind = "body"
    RS = mode == "decode" ? sprintf("%c", 1) : "\n"
}

mode == "decode" { printf "%s.", decode($0); exit }

# Every line below the path's own entries is a descendant or a later sibling.
$1 == p && $2 != "label" {
    if ($2 == "attribute") { attr_start = $3; attr_end = $4; next }
    found = 1
    kind = $2; start = $3; end = $4; val = $5
    next
}

$6 == p {
    if (mode == "labels" && $2 == "label") print $5
    else if (mode == "blocks" && $2 == "block" && (want == "" || want == $5)) print $1
    else if (mode == "items" && $2 != "attribute" && $2 != "label") print $1
    else if (mode == "values" && $2 != "attribute" && $2 != "label") {
        if ($2 == "list" || $2 == "object") bad = 1
        else print $5
    }
    else if (mode == "keys" && kind != "object" && $2 == "attribute") print $5
    else if (mode == "keys" && kind == "object") print esc(key(substr($1, length(p) + 1)))
    else if (mode == "len" && kind != "object" && $2 == "attribute") count++
}

END {
    if (mode == "decode") exit
    if (!found && p != "") exit 1
    if (mode == "type") print kind
    else if (mode == "get") {
        if (kind == "block" || kind == "list" || kind == "object") exit 4
        printf "%s.", decode(val)
    } else if (mode == "len") {
        if (kind == "list" || kind == "object") print val
        else if (kind == "block" || kind == "body") print count + 0
        else exit 4
    } else if (mode == "labels" || mode == "blocks") {
        if (kind != "block" && kind != "body") exit 4
    } else if (mode == "items" || mode == "values") {
        if (kind != "list" || bad) exit 4
    } else if (mode == "keys") {
        if (kind != "block" && kind != "object" && kind != "body") exit 4
    } else if (mode == "span") {
        if (attr_start != "") print attr_start " " attr_end
        else print start " " end
    }
}

# Undoes the escapes of src/parse.awk: \\, \n, \r and \t.
function decode(v,    out, i, c) {
    out = ""
    while ((i = index(v, "\\")) > 0) {
        c = substr(v, i + 1, 1)
        out = out substr(v, 1, i - 1) (c == "n" ? "\n" : c == "r" ? "\r" : c == "t" ? "\t" : c)
        v = substr(v, i + 2)
    }
    return out v
}

function esc(v,    out, c) {
    out = ""
    while (match(v, /[\\\n\r\t]/)) {
        c = substr(v, RSTART, 1)
        out = out substr(v, 1, RSTART - 1) "\\" (c == "\n" ? "n" : c == "\r" ? "r" : c == "\t" ? "t" : c)
        v = substr(v, RSTART + 1)
    }
    return out v
}

# The key of a path segment: .name, or ["key"] escaped as by quoted() in src/parse.awk.
function key(sg,    out, i, c) {
    if (substr(sg, 1, 1) == ".") return substr(sg, 2)
    sg = substr(sg, 3, length(sg) - 4)
    out = ""
    while ((i = index(sg, "\\")) > 0) {
        c = substr(sg, i + 1, 1)
        out = out substr(sg, 1, i - 1) (c == "n" ? "\n" : c == "r" ? "\r" : c == "t" ? "\t" : c)
        sg = substr(sg, i + 2)
    }
    return out sg
}
