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
      # { terraform = "/nix/store/...-source/skills/terraform"; ... }
      # Drop straight into home-manager's programs.claude-code.skills.
      skills = builtins.listToAttrs (
        map (name: {
          inherit name;
          value = "${self}/skills/${name}";
        }) names
      );

      # Or import this to install every skill: imports = [ inputs.skills.homeManagerModules.default ];
      homeManagerModules.default =
        { lib, ... }:
        {
          programs.claude-code.skills = lib.mapAttrs (_: lib.mkDefault) self.skills;
        };
    };
}
