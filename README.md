# clanker-toolkit

My Claude Code skills, one per directory under [`skills/`](skills/). Each is a folder with a
`SKILL.md` (frontmatter `name` must match the folder) plus whatever it references.

| Skill | What |
| --- | --- |
| [`terraform`](skills/terraform/SKILL.md) | Provider-agnostic Terraform layout: per-env tfvars + backend.hcl, modules per component, mise tasks, pre-commit, OIDC CI deploys |

## Install

### Nix (home-manager)

```nix
# flake.nix
inputs.skills.url = "github:alexraskin/skills";

# home-manager: pick some...
programs.claude-code.skills = {
  inherit (inputs.skills.skills) terraform;
};

# ...or all of them
imports = [ inputs.skills.homeManagerModules.default ];
```

`nix flake update skills` to pull changes.

### Script

```bash
curl -fsSL https://raw.githubusercontent.com/alexraskin/skills/main/install.sh | bash            # all
curl -fsSL https://raw.githubusercontent.com/alexraskin/skills/main/install.sh | bash -s -- terraform
```

Clones to `~/.local/share/skills` and symlinks each skill into `~/.claude/skills/<name>`. Re-run to
update. `--list`, `--uninstall [names]`. Env: `SKILLS_TARGET` (another agent's skills dir),
`SKILLS_SRC`, `SKILLS_REPO`, `FORCE=1` to replace an existing non-symlink dir.

From a checkout it links the checkout itself, so edits are live:

```bash
mise trust && mise run install      # or: ./install.sh terraform
```

## Adding a skill

`skills/<name>/SKILL.md` with `name: <name>` and a specific `description` (it decides when Claude
loads the skill). `mise run check` validates frontmatter. Both install paths pick new folders up
automatically.
