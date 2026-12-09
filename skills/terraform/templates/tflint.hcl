config {
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# One block per provider that has a ruleset, pinned. Example:
# plugin "aws" {
#   enabled = true
#   version = "0.50.0"
#   source  = "github.com/terraform-linters/tflint-ruleset-aws"
# }
#
# Rulesets outside terraform-linters/ also need signing_key, copied from the ruleset's repo.
