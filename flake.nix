{
  description = "alexraskin's agent skills";

  outputs =
    { self }:
    let
      dirs = builtins.readDir ./skills;
      names = builtins.filter (
        n: dirs.${n} == "directory" && builtins.pathExists ./skills/${n}/SKILL.md
      ) (builtins.attrNames dirs);
    in
    {
      skills = builtins.listToAttrs (
        map (name: {
          inherit name;
          value = "${self}/skills/${name}";
        }) names
      );

      homeManagerModules.default =
        { config, lib, ... }:
        let
          cfg = config.agentSkills;
        in
        {
          options.agentSkills = {
            claude.enable = lib.mkEnableOption "skills in Claude Code" // { default = true; };
            codex.enable = lib.mkEnableOption "skills in Codex (~/.codex/skills)" // { default = true; };
          };

          config = lib.mkMerge [
            (lib.mkIf cfg.claude.enable {
              programs.claude-code.skills = lib.mapAttrs (_: lib.mkDefault) self.skills;
            })
            (lib.mkIf cfg.codex.enable {
              # recursive: real dirs with per-file links, in case Codex skips symlinked dirs
              home.file = lib.mapAttrs' (
                name: path:
                lib.nameValuePair ".codex/skills/${name}" {
                  source = path;
                  recursive = true;
                }
              ) self.skills;
            })
          ];
        };
    };
}
