{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.strata;
  inherit (lib)
    mkEnableOption
    mkOption
    mkIf
    types
    ;

  validEngines = lib.all (
    e: (e ? engineRelPath) && (e ? componentRelPath) && (e ? componentId)
  ) cfg.engines;

  parentDirsOf =
    engine:
    let
      parent = builtins.dirOf engine.componentRelPath;
      parts = lib.splitString "/" parent;
    in
    lib.genList (i: lib.concatStringsSep "/" (lib.take (i + 1) parts)) (lib.length parts);

  userRules =
    user:
    let
      u = config.users.users.${user};
      home = u.home;
      group = u.group;
      base = "${home}/.local/share/strata/components";
      dirs = lib.unique (lib.concatMap parentDirsOf cfg.engines);
    in
    [ "d \"${base}\" 0755 ${user} ${group} -" ]
    ++ map (p: "d \"${base}/${p}\" 0755 ${user} ${group} -") dirs
    ++ map (
      e: "L+ \"${base}/${e.componentRelPath}\" - ${user} ${group} - \"${e}/${e.engineRelPath}\""
    ) cfg.engines;
in
{
  options.services.strata = {
    enable = mkEnableOption "Strata local inference engine (Terminal and engines)";

    package = mkOption {
      type = types.package;
      default = pkgs.callPackage ./strata.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./strata.nix { }";
      description = "Strata Terminal package to install.";
    };

    engines = mkOption {
      type = types.listOf types.package;
      default = [ ];
      example = lib.literalExpression ''
        [
          inputs.strata-nix.packages.${pkgs.system}.strata-q4-lite-hip-rx6000
          inputs.strata-nix.packages.${pkgs.system}.strata-glimmer-hip-rx6000
        ]
      '';
      description = ''
        Strata engine packages (from strata-nix) to link into each user's
        ~/.local/share/strata/components directory.
      '';
    };

    users = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "alice" ];
      description = ''
        Users whose ~/.local/share/strata/components gets symlinks to
        {option}`services.strata.engines`. When empty, only the package is
        installed system-wide.
      '';
    };

    manageGroups = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Add {option}`services.strata.users` to the video and render groups so
        they can access /dev/kfd and /dev/dri on AMD systems.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = validEngines;
        message = "services.strata.engines: every package must be a Strata engine from strata-nix (with passthru.engineRelPath, componentRelPath and componentId).";
      }
    ];

    environment.systemPackages = [ cfg.package ];

    users.groups = mkIf (cfg.manageGroups && cfg.users != [ ]) {
      video = { };
      render = { };
    };

    users.users = mkIf (cfg.manageGroups && cfg.users != [ ]) (
      lib.genAttrs cfg.users (_: {
        extraGroups = [
          "video"
          "render"
        ];
      })
    );

    systemd.tmpfiles.rules = lib.flatten (map userRules cfg.users);
  };
}
