---
name: terraform
description: Opinionated, provider-agnostic Terraform/OpenTofu layout and conventions - one root config with per-env tfvars and backend files, components as modules, consistent naming and tagging, secrets from a secret store, mise tasks, pre-commit (tflint, terraform-docs, trivy), and CI deploys with short-lived OIDC credentials. Use when creating, scaffolding, or restructuring Terraform/IaC for any provider, adding a module or environment, or wiring Terraform into mise, pre-commit, and CI.
---

# Terraform conventions

These conventions don't depend on a provider. Where a rule needs a provider-specific mechanism (tags, secret store, credentials), the rule says what to achieve; look up how the provider in use does it rather than assuming.

## Settings

The rest of this skill uses these placeholders. Resolve each one in this order: the repo (existing `envs/*.backend.hcl`, `versions.tf`, `*.tfvars`), then the user's CLAUDE.md or memory (e.g. `terraform skill: state_backend=s3, state_bucket=acme-tfstate`), then the default. Ask the user only when a value has no default and nothing above sets it.

| Placeholder | Default | Meaning |
| --- | --- | --- |
| `<project>` | repo name, kebab-case | Prefix for resource names and state keys |
| `<tf_root>` | `infrastructure/terraform` | Root config directory |
| `<envs>` | `dev`, `prod` | Environment names |
| `<state_backend>` | none, so ask | Backend type (`s3`, `gcs`, `azurerm`, `http`, ...) and its fixed settings (bucket, region, endpoint) |
| `<secret_store>` | none, so ask | Where secrets live (SSM, Vault, 1Password, Secrets Manager, ...) and its path prefix |

**Existing repos come first.** If the repo already has a Terraform layout, follow it and use these conventions only to fill gaps. Restructure to this layout only when scaffolding new Terraform or when the user asks.

## Layout

One root config serves every env. Envs differ only in `envs/<env>.tfvars` and `envs/<env>.backend.hcl`. No per-env dirs, no workspaces.

```text
<tf_root>/
├── versions.tf providers.tf locals.tf data.tf main.tf variables.tf outputs.tf
├── .terraform.lock.hcl   # committed; lock files live only at roots, never in modules
├── envs/<env>.{tfvars,backend.hcl}
├── modules/<thing>/      # snake_case, one per component that exists; owns everything for it; never scaffold empty
└── bootstrap/            # only if deploying from CI: OIDC trust + deploy identities, applied by hand, own state
```

A repo that manages unrelated stacks (e.g. an infra repo spanning several providers or accounts) gets one root per stack under `<tf_root>/<stack>/`, each with this layout. Don't put unrelated stacks in one root just because they share a repo: separate roots keep plans small and blast radius contained.

## Files split by block type

This applies to roots, modules, and bootstrap alike. Never mix block types in one file. Create a file only when it has content, except that modules always have `main.tf`, `variables.tf`, `outputs.tf`. When `main.tf` gets large, split resources by component (`iam.tf`, `dns.tf`).

- `versions.tf`: `terraform {}` only. `required_version = ">= 1.10"`, every provider pinned `~>` its current major. Root: an empty backend block (`backend "<type>" {}`), filled by `envs/<env>.backend.hcl`.
- `providers.tf`: roots/bootstrap only. Wire tagging defaults here when the provider supports them. Extra regions or accounts via aliases, each with a why-comment.
- `variables.tf`: `environment` validated with `contains([<envs>], var.environment)`. Descriptions on non-obvious ones. Optional features: `""`/`false` default + `count`.
- `locals.tf`, `data.tf`, `outputs.tf` (what scripts/CI/frontends need), `main.tf` (`module` calls; `resource` only for glue that spans modules).

Root `locals.tf`:

```hcl
locals {
  name = "<project>-${var.environment}"

  tags = merge(var.tags, {
    Project     = "<project>"
    Environment = var.environment
    ManagedBy   = "terraform"
  })
}
```

## Rules

- **Naming.** Every resource name derives from `local.name` (`${local.name}-api`). Add a suffix such as an account ID where names must be globally unique. Consistent prefixes are what let deploy credentials be scoped by name.
- **Tagging.** Every resource carries `local.tags` (or the provider's equivalent: labels, freeform tags) so it can be traced to a project and env. Prefer the provider's default-tags mechanism in `providers.tf`; otherwise pass tags into each module. If a provider has no tags at all but has a free-text field (`comment`, `description`, `notes`), set it to `managed-by:terraform;application:<project>` via a local, passed into modules as a variable with no default. If it has neither, skip it.
- **Modules own their component.** Put everything that can live in a module in a module. The root keeps only what can't: backend, providers, naming/tags locals, env variables, module calls, outputs, and glue between modules. A component's resources, data sources, access policies, logs, and secret lookups (the root passes the secret's path) all live in its module.
- **Module shape.** Main resource `this`. Take `name` + plain inputs (IDs, hostnames, ARNs from other modules). No `provider` blocks (aliases via `configuration_aliases`). Name modules for the component (`ddns`, `api`), not the provider service, since they carry app-specific config.
- **Registry first.** Before hand-writing a module's resources, search the [Terraform Registry](https://registry.terraform.io) for an established, maintained module for that provider. If one fits, the component module calls it: pin `version = "~> <major>.0"`, pass `name` from `local.name`, and keep app-specific config in the component module. Hand-write only when no module fits or one would pull in far more than the component needs, and say why in a comment.
- **Secrets** come from `<secret_store>` via a data source, never from tfvars or committed files. Per-project secrets live under `<project>/<env>/...` in it. Provider credentials come from environment variables or the CLI's own auth, never from variables in tfvars.
- **tfvars** hold `environment` and per-env differences only. Prod enables deletion protection wherever the provider has it; dev is looser. Comment magic IDs (`zone_id = "..." # example.com`).
- **Comments** only for the non-obvious (why, constraint, magic ID). No section banners, no restating block names.

## State

One remote backend with locking for every env, key `<project>/<env>/terraform.tfstate`. Bootstrap uses `<project>/bootstrap/terraform.tfstate`, with its backend fully configured in its own block (no partial config). S3-compatible object stores (Cloudflare R2, OCI Object Storage, MinIO) work with the `s3` backend; check that the store supports the locking method you pick.

`envs/<env>.backend.hcl` holds the env's settings for `<state_backend>`. For `s3`:

```hcl
bucket       = "<bucket>"
key          = "<project>/<env>/terraform.tfstate"
region       = "<region>"
use_lockfile = true
encrypt      = true
```

## Tooling templates

Copy from this skill's `templates/` dir rather than rewriting. The templates assume `<tf_root>` is `infrastructure/terraform`; replace that path if it differs, and add one loop entry in `tf:validate` per root. Pinned versions in them are examples: before copying, check each tool's latest release (`gh release view -R <owner>/<repo> --json tagName`) and bump the pin.

- `mise.toml`: tools + `tf:init|validate|plan|apply|destroy` (env via `TF_ENV`, default `dev`; destroy requires an explicit `TF_ENV`) + `lint`. `tf:validate` inits each root with `-backend=false -lockfile=readonly`, never a module. Run `mise lock` and commit `mise.lock`; rerun after `[tools]` changes. Add `depends` on plan/destroy when Terraform reads a build artifact. The tasks are plain shell, so if the repo uses `make` or `just` instead, port them there. For OpenTofu, swap `terraform` for `tofu`.
- `pre-commit-config.yaml` → `.pre-commit-config.yaml`: fmt, tflint, terraform-docs, validate (a local hook running `mise run tf:validate`, not pre-commit-terraform's `terraform_validate`, which inits every module and leaves lock files there) + trivy on pre-push, gitleaks, actionlint, codespell, hygiene. Drop hooks that don't apply. Setup: `mise install && pre-commit install`.
- `tflint.hcl` → `.tflint.hcl`: add one ruleset per provider that has one (search GitHub for `tflint-ruleset-<provider>`), pinned. Rulesets outside `terraform-linters/` need a `signing_key`: copy it verbatim from the ruleset's README or repo, never from memory. Disabled rules need a why-comment.
- `terraform-docs.yml` → `.terraform-docs.yml`: injects docs into each dir's `README.md`.

`.gitignore`: `.terraform/`, `<tf_root>/.build/`, `*.tfplan`, `*.tfstate`, `*.tfstate.backup`.

## CI

When deploying from CI, read [references/ci-oidc.md](references/ci-oidc.md).
