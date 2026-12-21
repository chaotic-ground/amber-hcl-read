# amber-hcl-read

Reads [HCL](https://github.com/hashicorp/hcl) in [Amber](https://amber-lang.com) scripts:
OpenTofu and Terraform configuration, `.terraform.lock.hcl`, and other files in HCL's native syntax.
It needs only a POSIX awk.

## Usage

Add it to your `Jura.toml` and run `jura install`:

```toml
[dependencies]
"github.com/chaotic-ground/amber-hcl-read" = "main"
```

Parse the text once, then read from the index that `hcl_parse` returns:

```ab
import { file_read } from "std/fs"
import { hcl_parse, hcl_blocks, hcl_labels, hcl_get, hcl_values } from "github.com/chaotic-ground/amber-hcl-read/hcl_read.ab"

main {
    const index = hcl_parse(file_read(".terraform.lock.hcl")?)?
    for provider in hcl_blocks(index, "", "provider")? {
        echo("{hcl_labels(index, provider)?[0]} {hcl_get(index, "{provider}.version")?}")
        echo(hcl_values(index, "{provider}.hashes")?)
    }
}
```

## Paths

A path starts from the document body and chains:

- `.name` for an attribute, a block type or an object key;
- `["label"]` for each block label, and for keys that are not identifiers, with `\"` and `\\` escaped;
- `[0]` for a list item, and for one of several blocks with the same type and labels.

So `.provider["registry.opentofu.org/hashicorp/http"].hashes[0]` is the first hash of that provider,
and `.resource["aws_instance"]["web"].ingress[1].port` is the port of the second `ingress` block.
A block that is the only one with its type and labels has no `[n]`.
`hcl_blocks` returns the paths in this form.

## Expressions

Strings, heredocs, numbers, booleans, `null`, lists and objects are read as values.
Anything else, such as `var.ami`, `max(1, 2)`, a `for` expression or a string with `${…}`,
is kept as an `expr` and `hcl_get` returns its text as written.

## Functions

The functions fail with status 1 if nothing is at `path` and 4 if it is of another kind.
This list is generated from the doc comments by `scripts/docs.sh`, which runs `amber docs`.

<!-- docs start -->

### `hcl_parse`

```ab
pub fun hcl_parse(doc: Text): Text?
```

Parses HCL `doc` into an index for the other functions. Fails with status 2 on a syntax
error, after printing the line and the problem to stderr.

### `hcl_parse_file`

```ab
pub fun hcl_parse_file(path: Text): Text?
```

Reads and parses the HCL file at `path`.

### `hcl_blocks`

```ab
pub fun hcl_blocks(index: Text, path: Text, kind: Text): [Text]?
```

Returns the paths of the blocks of type `kind` in the body at `path` ("" for the document),
in document order. An empty `kind` matches every type.

### `hcl_get`

```ab
pub fun hcl_get(index: Text, path: Text): Text?
```

Returns the value at `path`: strings decoded, numbers and booleans as written, `null`,
and other expressions as their source text. Fails for blocks, lists and objects.

### `hcl_get_bool`

```ab
pub fun hcl_get_bool(index: Text, path: Text): Bool?
```

Returns the boolean at `path`. Fails if it is not one.

### `hcl_get_int`

```ab
pub fun hcl_get_int(index: Text, path: Text): Int?
```

Returns the whole number at `path`. Fails if it is not one.

### `hcl_get_num`

```ab
pub fun hcl_get_num(index: Text, path: Text): Num?
```

Returns the number at `path`. Fails if it is not one.

### `hcl_has`

```ab
pub fun hcl_has(index: Text, path: Text): Bool
```

Tells whether `index` has a value or block at `path`.

### `hcl_items`

```ab
pub fun hcl_items(index: Text, path: Text): [Text]?
```

Returns the paths of the items of the list at `path`.

### `hcl_keys`

```ab
pub fun hcl_keys(index: Text, path: Text): [Text]?
```

Returns the attribute names of the block at `path`, or the keys of the object at `path`.

### `hcl_labels`

```ab
pub fun hcl_labels(index: Text, path: Text): [Text]?
```

Returns the labels of the block at `path`.

### `hcl_len`

```ab
pub fun hcl_len(index: Text, path: Text): Int?
```

Returns the number of items of the list, keys of the object, or attributes of the block
at `path`.

### `hcl_source`

```ab
pub fun hcl_source(doc: Text, index: Text, path: Text): Text?
```

Returns the source text of the block, attribute or value at `path` in `doc`, as written.
An attribute's text runs from its name to the end of its value.

### `hcl_type`

```ab
pub fun hcl_type(index: Text, path: Text): Text?
```

Returns the kind of the value at `path`: block, string, number, bool, null, list, object
or expr (any other expression). The empty path is the whole document, of kind body.

### `hcl_values`

```ab
pub fun hcl_values(index: Text, path: Text): [Text]?
```

Returns the values of the items of the list at `path`, as `hcl_get` does.
Fails if an item is a list or an object.

<!-- docs end -->

## License

[MPL-2.0](LICENSE)
