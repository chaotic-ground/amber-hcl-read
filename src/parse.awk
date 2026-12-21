# Parses HCL native syntax from stdin into the index that src/query.awk reads.
# Each index line is: path TAB kind TAB start TAB end TAB value TAB parent.
# Kinds: block (value: type), label, attribute (value: name), string, number, bool,
# null, list and object (value: length), expr (value: source text).
# start and end are 1-based byte offsets of the source text. Exits 2 on a syntax error.
BEGIN {
    hex = "0123456789abcdef"
    # HCL text does not hold a raw U+0001, so the whole input is one record.
    RS = sprintf("%c", 1)
    SEP = sprintf("%c", 28)
    ne = 0
    nb = 0
}

{ s = s sep $0; sep = RS }

END {
    n = length(s)
    pos = 1
    body("", "")
    if (pos <= n) fail("unexpected " show(substr(s, pos, 1)))
    for (i = 1; i <= ne; i++) {
        print fix(P[i]) "\t" K[i] "\t" B[i] "\t" E[i] "\t" esc(V[i]) "\t" fix(R[i])
    }
}

function show(c) { return c == "" ? "the end" : c == "\n" ? "a newline" : "\"" c "\"" }

function fail(msg,    line, i) {
    line = 1
    for (i = 1; i < pos && i <= n; i++) if (substr(s, i, 1) == "\n") line++
    printf "line %d: %s\n", line, msg > "/dev/stderr"
    exit 2
}

# Escapes backslashes, newlines, carriage returns and tabs so a value fits on one line.
function esc(v,    out, c) {
    out = ""
    while (match(v, /[\\\n\r\t]/)) {
        c = substr(v, RSTART, 1)
        out = out substr(v, 1, RSTART - 1) "\\" (c == "\n" ? "n" : c == "\r" ? "r" : c == "\t" ? "t" : c)
        v = substr(v, RSTART + 1)
    }
    return out v
}

# A path segment for a key: .name for identifiers, otherwise ["key"] with \ and " escaped.
function seg(k) {
    if (k ~ /^[A-Za-z_][A-Za-z0-9_-]*$/) return "." k
    return quoted(k)
}

# ["key"] with \ and " escaped, and newlines, carriage returns and tabs as \n, \r and \t.
function quoted(k,    out, c) {
    out = ""
    while (match(k, /[\\"\n\r\t]/)) {
        c = substr(k, RSTART, 1)
        out = out substr(k, 1, RSTART - 1) "\\" (c == "\n" ? "n" : c == "\r" ? "r" : c == "\t" ? "t" : c)
        k = substr(k, RSTART + 1)
    }
    return "[\"" out k "\"]"
}

# Replaces each block marker SEP id SEP with [n] when its type and labels repeat, else "".
function fix(p,    out, a, b, id) {
    out = ""
    while ((a = index(p, SEP)) > 0) {
        b = index(substr(p, a + 1), SEP)
        id = substr(p, a + 1, b - 1)
        out = out substr(p, 1, a - 1) (count[key[id]] > 1 ? "[" occ[id] "]" : "")
        p = substr(p, a + b + 1)
    }
    return out p
}

function add(p, k, st, en, v, parent) {
    ne++
    P[ne] = p; K[ne] = k; B[ne] = st; E[ne] = en; V[ne] = v; R[ne] = parent
    return ne
}

function at(k) { return substr(s, pos, length(k)) == k }

# Skips blanks and /* */ comments; a line comment is skipped up to its newline.
function blanks(    c, e) {
    while (pos <= n) {
        c = substr(s, pos, 1)
        if (c == " " || c == "\t" || c == "\r") { pos++; continue }
        if (c == "#" || at("//")) {
            while (pos <= n && substr(s, pos, 1) != "\n") pos++
            return
        }
        if (at("/*")) {
            e = index(substr(s, pos + 2), "*/")
            if (e == 0) fail("unterminated comment")
            pos += e + 3
            continue
        }
        return
    }
}

function spaces() {
    while (1) {
        blanks()
        if (pos <= n && substr(s, pos, 1) == "\n") pos++
        else return
    }
}

function is_ident_start(c) { return c ~ /^[A-Za-z_]$/ || c > "\177" }
function is_ident(c) { return c ~ /^[A-Za-z0-9_-]$/ || c > "\177" }

function ident(    st) {
    st = pos
    if (pos > n || !is_ident_start(substr(s, pos, 1))) return ""
    while (pos <= n && is_ident(substr(s, pos, 1))) pos++
    return substr(s, st, pos - st)
}

# Parses a body up to EOF or, with closing "}", up to that brace (left unread).
function body(prefix, owner,    name, st, labels, nl, lab, c, k, id, i, t) {
    while (1) {
        spaces()
        if (pos > n) {
            if (owner != "") fail("missing \"}\"")
            return
        }
        if (substr(s, pos, 1) == "}") {
            if (owner == "") fail("unexpected \"}\"")
            return
        }
        st = pos
        name = ident()
        if (name == "") fail("expected an attribute or block, found " show(substr(s, pos, 1)))
        blanks()
        if (at("=") && !at("==")) {
            pos++
            i = add(prefix "." name, "attribute", st, 0, name, prefix)
            E[i] = E[value(prefix "." name, prefix, 1)]
            end_item(owner)
            continue
        }
        nl = 0
        k = prefix "." name
        while (1) {
            blanks()
            c = substr(s, pos, 1)
            if (c == "{") break
            if (c == "\"") {
                t = template(1)
                if (t == "") fail("a block label cannot hold an interpolation")
                lab[++nl] = TEXT
            } else if (is_ident_start(c)) {
                lab[++nl] = ident()
            } else fail("expected a block label or \"{\", found " show(c))
            k = k quoted(lab[nl])
        }
        nb++
        id = nb
        key[id] = k
        occ[id] = count[k]++
        k = k SEP id SEP
        i = add(k, "block", st, 0, name, prefix)
        for (t = 1; t <= nl; t++) add(k "@" (t - 1), "label", st, st, lab[t], k)
        pos++
        body(k, name)
        E[i] = pos
        pos++
        end_item(owner)
    }
}

# After an attribute or block: a newline, EOF, or the closing brace of the body.
function end_item(owner,    c) {
    blanks()
    if (pos > n) return
    c = substr(s, pos, 1)
    if (c == "\n") { pos++; return }
    if (c == "}" && owner != "") return
    fail("expected a newline, found " show(c))
}

# Reads a quoted template. Returns "" if it interpolates, else "s" with the text in TEXT.
# With strict set, fails on an interpolation.
function template(strict,    out, c, d, interp, cp) {
    pos++
    out = ""
    interp = 0
    while (1) {
        if (pos > n) fail("unterminated string")
        c = substr(s, pos, 1)
        if (c == "\n") fail("unterminated string")
        if (c == "\"") { pos++; break }
        if (c == "\\") {
            d = substr(s, pos + 1, 1)
            pos += 2
            if (d == "n") out = out "\n"
            else if (d == "r") out = out "\r"
            else if (d == "t") out = out "\t"
            else if (d == "\"") out = out "\""
            else if (d == "\\") out = out "\\"
            else if (d == "u") { cp = hexn(4); out = out utf8(cp) }
            else if (d == "U") { cp = hexn(8); out = out utf8(cp) }
            else fail("invalid escape \\" d)
            continue
        }
        if (at("$${") || at("%%{")) { out = out c "{"; pos += 3; continue }
        if (at("${") || at("%{")) {
            if (strict) fail("a block label cannot hold an interpolation")
            interp = 1
            pos += 2
            skip_nested("}")
            continue
        }
        out = out c
        pos++
    }
    TEXT = out
    return interp ? "" : "s"
}

function hexn(k,    i, c, v, d) {
    v = 0
    for (i = 0; i < k; i++) {
        c = tolower(substr(s, pos + i, 1))
        d = index(hex, c)
        if (c == "" || d == 0) fail("invalid unicode escape")
        v = v * 16 + d - 1
    }
    pos += k
    return v
}

function utf8(cp) {
    if (cp < 128) return sprintf("%c", cp)
    if (cp < 2048) return sprintf("%c%c", 192 + int(cp / 64), 128 + cp % 64)
    if (cp < 65536) return sprintf("%c%c%c", 224 + int(cp / 4096), 128 + int(cp / 64) % 64, 128 + cp % 64)
    return sprintf("%c%c%c%c", 240 + int(cp / 262144), 128 + int(cp / 4096) % 64, 128 + int(cp / 64) % 64, 128 + cp % 64)
}

# Skips to the given closing bracket, through nested brackets, strings and heredocs.
function skip_nested(closer,    c, depth) {
    depth = 1
    while (1) {
        if (pos > n) fail("missing " show(closer))
        c = substr(s, pos, 1)
        if (c == "\"") { template(0); continue }
        if (at("<<") && heredoc_start()) { heredoc(); continue }
        if (c == "#" || at("//") || at("/*")) { blanks(); continue }
        if (c == "(" || c == "[" || c == "{") depth++
        else if (c == ")" || c == "]" || c == "}") {
            depth--
            if (depth == 0) { pos++; return }
        }
        pos++
    }
}

function heredoc_start(    rest) {
    rest = substr(s, pos + 2, 1)
    if (rest == "-") rest = substr(s, pos + 3, 1)
    return is_ident_start(rest)
}

# Reads a heredoc; sets TEXT and returns "" if it interpolates, else "s".
function heredoc(    strip, id, lines, nl, line, e, i, min, w, out, interp, t) {
    pos += 2
    strip = 0
    if (substr(s, pos, 1) == "-") { strip = 1; pos++ }
    id = ident()
    blanks()
    if (substr(s, pos, 1) != "\n") fail("expected a newline after the heredoc marker")
    pos++
    nl = 0
    while (1) {
        if (pos > n) fail("unterminated heredoc " id)
        e = index(substr(s, pos), "\n")
        line = e ? substr(s, pos, e - 1) : substr(s, pos)
        t = line
        sub(/^[ \t]+/, "", t)
        sub(/[ \t\r]+$/, "", t)
        if (t == id) {
            pos += length(line) - length(substr(line, index(line, id) + length(id)))
            break
        }
        lines[++nl] = line
        pos += e ? e : length(line)
        if (!e) fail("unterminated heredoc " id)
    }
    if (strip) {
        min = -1
        for (i = 1; i <= nl; i++) {
            if (lines[i] ~ /^[ \t]*$/) continue
            match(lines[i], /^[ \t]*/)
            if (min < 0 || RLENGTH < min) min = RLENGTH
        }
        if (min > 0) for (i = 1; i <= nl; i++) lines[i] = substr(lines[i], min + 1)
    }
    out = ""
    for (i = 1; i <= nl; i++) out = out lines[i] "\n"
    interp = 0
    w = out
    gsub(/\$\$\{/, "", w)
    gsub(/%%\{/, "", w)
    if (w ~ /[$%]\{/) interp = 1
    gsub(/\$\$\{/, "${", out)
    gsub(/%%\{/, "%{", out)
    TEXT = out
    return interp ? "" : "s"
}

# Tells whether pos is at the end of a value: a newline, EOF, a comment, or , ] } ).
function at_end(    c, save) {
    save = pos
    blanks()
    c = substr(s, pos, 1)
    pos = save
    if (c == "" || c == "," || c == "]" || c == "}" || c == ")" || c == "\n") return 1
    return 0
}

# Parses a value at pos into entries under p and returns its entry. nl_ends: a newline ends it.
function value(p, parent, nl_ends,    st, mark, c, i, cnt, k, t, num) {
    blanks()
    st = pos
    mark = ne
    c = substr(s, pos, 1)
    if (c == "\"") {
        t = template(0)
        if (t != "" && at_end()) return add(p, "string", st, pos - 1, TEXT, parent)
    } else if (at("<<") && heredoc_start()) {
        t = heredoc()
        if (t != "" && at_end()) return add(p, "string", st, pos - 1, TEXT, parent)
    } else if (c == "[" && !for_expr()) {
        i = add(p, "list", st, 0, 0, parent)
        pos++
        cnt = 0
        while (1) {
            spaces()
            if (substr(s, pos, 1) == "]") break
            value(p "[" cnt "]", p, 0)
            cnt++
            spaces()
            c = substr(s, pos, 1)
            if (c == ",") { pos++; continue }
            if (c != "]") fail("expected \",\" or \"]\", found " show(c))
        }
        pos++
        V[i] = cnt
        E[i] = pos - 1
        if (at_end()) return i
    } else if (c == "{" && !for_expr()) {
        i = add(p, "object", st, 0, 0, parent)
        pos++
        cnt = 0
        while (1) {
            spaces()
            c = substr(s, pos, 1)
            if (c == "}") break
            if (c == "\"") {
                if (template(0) == "") fail("object keys with interpolations are not supported")
                k = TEXT
            } else if (c == "(") {
                t = pos
                pos++
                skip_nested(")")
                k = substr(s, t, pos - t)
            } else {
                k = ident()
                if (k == "") fail("expected an object key, found " show(c))
            }
            blanks()
            c = substr(s, pos, 1)
            if (c != "=" && c != ":") fail("expected \"=\" or \":\" after an object key")
            pos++
            value(p seg(k), p, 1)
            cnt++
            blanks()
            c = substr(s, pos, 1)
            if (c == "," || c == "\n") { pos++; continue }
            if (c != "}") fail("expected \",\", a newline or \"}\", found " show(c))
        }
        pos++
        V[i] = cnt
        E[i] = pos - 1
        if (at_end()) return i
    } else if (c ~ /[0-9-]/) {
        if (match(substr(s, pos), /^-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?/)) {
            num = substr(s, pos, RLENGTH)
            pos += RLENGTH
            if (!is_ident(substr(s, pos, 1)) && substr(s, pos, 1) != "." && at_end()) {
                return add(p, "number", st, pos - 1, num, parent)
            }
        }
    } else if (is_ident_start(c)) {
        k = ident()
        if ((k == "true" || k == "false" || k == "null") && substr(s, pos, 1) != "." && substr(s, pos, 1) != "(" && at_end()) {
            return add(p, k == "null" ? "null" : "bool", st, pos - 1, k, parent)
        }
    }
    ne = mark
    pos = st
    raw(nl_ends)
    t = substr(s, st, pos - st)
    sub(/[ \t\r]+$/, "", t)
    if (t == "") fail("expected a value, found " show(substr(s, st, 1)))
    return add(p, "expr", st, st + length(t) - 1, t, parent)
}

function for_expr(    save, w, c) {
    save = pos
    pos++
    spaces()
    w = ident()
    c = substr(s, pos, 1)
    pos = save
    return w == "for" && (c == " " || c == "\t" || c == "\n")
}

# Skips an expression up to , ] } ) at depth 0 or, with nl_ends, a newline or comment.
function raw(nl_ends,    c) {
    while (pos <= n) {
        c = substr(s, pos, 1)
        if (c == "," || c == "]" || c == "}" || c == ")") return
        if (c == "\n" && nl_ends) return
        if (c == "#" || at("//")) {
            if (nl_ends) return
            blanks()
            continue
        }
        if (at("/*")) { blanks(); continue }
        if (c == "=" && !at("==") && index("=!<>", substr(s, pos - 1, 1)) == 0) fail("unexpected \"=\"")
        if (c == "\"") { template(0); continue }
        if (at("<<") && heredoc_start()) { heredoc(); continue }
        if (c == "(" || c == "[" || c == "{") { pos++; skip_nested(c == "(" ? ")" : c == "[" ? "]" : "}"); continue }
        pos++
    }
}
