#!/usr/bin/env bash
# Install skills from this repo into ~/.claude/skills as symlinks.
#
#   ./install.sh                   all skills
#   ./install.sh terraform foo     just these
#   ./install.sh --list            what's available
#   ./install.sh --uninstall [..]  remove our symlinks (all, or just these)
#
# Remote: curl -fsSL https://raw.githubusercontent.com/alexraskin/skills/main/install.sh | bash -s -- [args]
#
# Env: SKILLS_REPO (git url), SKILLS_SRC (clone dir, default ~/.local/share/skills),
#      SKILLS_TARGET (default ~/.claude/skills), FORCE=1 to replace existing non-symlink dirs.
set -euo pipefail

repo="${SKILLS_REPO:-https://github.com/alexraskin/skills.git}"
target="${SKILLS_TARGET:-$HOME/.claude/skills}"

# Run from a checkout: use it. Piped through curl: clone or update a copy.
here=""
if [ -f "${BASH_SOURCE[0]:-}" ]; then here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; fi
if [ -n "$here" ] && [ -d "$here/skills" ]; then
  src="$here"
else
  src="${SKILLS_SRC:-$HOME/.local/share/skills}"
  if [ -d "$src/.git" ]; then
    git -C "$src" pull --ff-only --quiet
  else
    git clone --quiet "$repo" "$src"
  fi
fi

available() { for d in "$src"/skills/*/; do [ -f "$d/SKILL.md" ] && basename "$d"; done; }

mode=install
case "${1:-}" in
  --list | -l) available; exit 0 ;;
  --uninstall | -u) mode=uninstall; shift ;;
  --help | -h) sed -n '2,13p' "$0" 2>/dev/null || true; exit 0 ;;
esac

if [ $# -gt 0 ]; then names=("$@"); else mapfile -t names < <(available); fi

mkdir -p "$target"
for name in "${names[@]}"; do
  from="$src/skills/$name"
  to="$target/$name"
  if [ ! -f "$from/SKILL.md" ]; then
    echo "skip  $name: no such skill (try --list)" >&2
    continue
  fi

  if [ "$mode" = uninstall ]; then
    if [ -L "$to" ] && [ "$(readlink "$to")" = "$from" ]; then
      rm "$to" && echo "rm    $name"
    fi
    continue
  fi

  if [ -e "$to" ] && [ ! -L "$to" ]; then
    if [ "${FORCE:-0}" != 1 ]; then
      echo "skip  $name: $to exists and isn't a symlink (managed by nix?). FORCE=1 to replace." >&2
      continue
    fi
    rm -rf "$to"
  fi
  ln -sfn "$from" "$to" && echo "link  $name -> $from"
done

[ "$mode" = install ] && echo "Restart Claude Code to pick up changes."
exit 0
