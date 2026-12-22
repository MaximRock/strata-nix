{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.strata;
  inherit (lib)
    mkEnableOption
    mkOption
    mkIf
    types
    ;

  validEngines = lib.all (
    e: (e ? engineRelPath) && (e ? componentRelPath) && (e ? componentId)
  ) cfg.engines;

  linkCommands = lib.concatMapStringsSep "\n" (
    engine:
    let
      dest = "${cfg.componentsDir}/${engine.componentRelPath}";
      target = "${engine}/${engine.engineRelPath}";
    in
    ''
      run ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg (builtins.dirOf dest)}
      if [ -L ${lib.escapeShellArg dest} ] || [ ! -e ${lib.escapeShellArg dest} ]; then
        run ${pkgs.coreutils}/bin/ln -sfnT ${lib.escapeShellArg target} ${lib.escapeShellArg dest}
      else
        echo "strata: keeping existing non-symlink path ${dest}" >&2
      fi
    ''
  ) cfg.engines;
in
{
  options.programs.strata = {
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
        with inputs.strata-nix.packages.${pkgs.system}; [
          strata-q4-lite-hip-rx6000
          strata-glimmer-hip-rx6000
        ]
      '';
      description = ''
        Strata engine packages (from strata-nix). Symlinks are created in
        {option}`programs.strata.componentsDir` so Strata finds and uses them.
      '';
    };

    componentsDir = mkOption {
      type = types.str;
      default = "${config.xdg.dataHome}/strata/components";
      defaultText = lib.literalExpression ''"''${config.xdg.dataHome}/strata/components"'';
      description = ''
        The Strata components directory. Strata normally uses
        $XDG_DATA_HOME/strata/components; this module creates symlinks to the
        selected engine packages inside it.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = validEngines;
        message = "programs.strata.engines: every package must be a Strata engine from strata-nix (with passthru.engineRelPath, componentRelPath and componentId).";
      }
    ];

    home.packages = [ cfg.package ];

    home.sessionVariables.STRATA_COMPONENTS_DIR = cfg.componentsDir;

    home.activation.strataEngines = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ -d ${lib.escapeShellArg cfg.componentsDir} ]; then
        run ${pkgs.findutils}/bin/find ${lib.escapeShellArg cfg.componentsDir} \
          -type l -lname '/nix/store/*' -delete
      fi
      run ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg cfg.componentsDir}
      ${linkCommands}
    '';
  };
}
