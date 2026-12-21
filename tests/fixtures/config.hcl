/* A block comment
   over two lines. */
resource "aws_instance" "web" {
  ami   = var.ami # a comment
  count = 2 // another
  ratio = -1.5e3
  on    = true
  off   = false
  none  = null
  tags  = { Name = "web", "a b" = "c", "q\"\\\n" = 5, nested = { deep = 1 } }
  user_data = <<-EOT
    #!/bin/sh
      echo hi
  EOT
  plain = <<EOT
hello
EOT
  shell = <<EOT
echo ${var.x}
EOT
  ingress { port = 80 }
  ingress {
    port = 443
    cidr = ["0.0.0.0/0", "::/0"]
  }
  cond = var.a ? "x" : "y"
  each = [for x in var.l : upper(x)]
  call = max(1, 2)
  sum  = 1 + 2
  esc  = "a\tb\u00e9 \"q\" \\ $${lit} %%{lit}"
  tpl  = "hi ${var.name}!"
  mixed = [1, "two", [3], { four = 4 }]
}

locals {
  multi = [
    "a",
    "b"
  ]
}

terraform {
  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
  }
}
