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

| Function | Returns |
| --- | --- |
| `hcl_parse(doc)` | The index of `doc`; fails with status 2 on a syntax error |
| `hcl_parse_file(path)` | The index of the file at `path` |
| `hcl_type(index, path)` | `block`, `string`, `number`, `bool`, `null`, `list`, `object` or `expr`; `body` for `""` |
| `hcl_has(index, path)` | Whether there is a value or block at `path` |
| `hcl_get(index, path)` | The value at `path`: strings decoded, other expressions as written |
| `hcl_get_int(index, path)` | The whole number at `path` |
| `hcl_get_num(index, path)` | The number at `path` |
| `hcl_get_bool(index, path)` | The boolean at `path` |
| `hcl_blocks(index, path, type)` | The paths of the blocks of `type` (any if `""`) in the body at `path` |
| `hcl_labels(index, path)` | The labels of the block at `path` |
| `hcl_keys(index, path)` | The attribute names of a block, or the keys of an object |
| `hcl_items(index, path)` | The paths of the items of a list |
| `hcl_values(index, path)` | The values of the items of a list, as `hcl_get` gives them |
| `hcl_len(index, path)` | The length of a list, or the number of keys or attributes |
| `hcl_source(doc, index, path)` | The text of a block, attribute or value as written in `doc` |

The functions fail with status 1 if nothing is at `path` and 4 if it is of another kind.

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

## License

[MPL-2.0](LICENSE)
