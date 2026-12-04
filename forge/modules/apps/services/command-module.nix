# Command line of a service process from a module of the command.
#
# The module has the format of
# `forge/upstream/lib/modules/generic/command-line.nix` with
# `prefix = [ "portable" ]`. Thus, a module of a package in Nixpkgs can give the
# command line of a service.
#
# `commandModule.environment` makes options of the module public. Each item is an
# environment variable in `environment` with the description, type and value of
# the option, and with the flag of the option. Thus, the user of a built service
# can change the option at run time, and `process.argv` does not contain the
# flag.
#
# All other options of the module with a string, integer, boolean or enum type
# are in `commandOptions`, except for internal, read-only and invisible
# options. The user of a built service can change these options at run time
# with a flag for each option (see `flag-name.nix`). A build evaluates the module with test values of each option (probes), and
# finds the arguments that change. The runner then replaces these arguments.
# An option is not in `commandOptions` if:
#
# - the evaluation with a probe fails,
# - the probes of a string or an integer do not give the same arguments with a
#   different value,
# - the option changes the executable, or
# - the option changes an argument that another option also changes.
#
# The probes test each option alone. Thus, if an option changes the arguments
# of another option, the result can be incorrect. If two options add arguments
# at the same position, the arguments are in the order of the options.
{
  # Non-module arguments (`lib.modules.importApply`).
  module-schema,
}:
{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  cfg = config.commandModule;

  flagName = import ./flag-name.nix lib;

  evalCommand =
    extraModules:
    lib.evalModules {
      class = null;
      modules = cfg.modules ++ extraModules;
    };

  command = evalCommand [ ];

  # The flags of `commandModule.environment` come from `environment`.
  environmentModules = [
    {
      portable.flags = lib.mapAttrs' (
        _: item: lib.nameValuePair item.flag (lib.mkForce null)
      ) cfg.environment;
    }
  ];

  argv = (evalCommand environmentModules).config.portable.argv;

  # `builtins.tryEval` that also forces `deep`. The result is `null` if the
  # evaluation fails.
  tryValue =
    deep: value:
    let
      result = builtins.tryEval (builtins.deepSeq deep value);
    in
    if result.success then result.value else null;

  # The module argv if the option at `path` has `value`, or `null` if the
  # evaluation fails.
  probeArgv =
    path: value:
    let
      probed =
        (evalCommand (environmentModules ++ [ (lib.setAttrByPath path (lib.mkOverride 10 value)) ]))
        .config.portable.argv;
    in
    tryValue probed probed;

  environmentOptions = map (item: item.option) (lib.attrValues cfg.environment);

  # The options of the command module that the user can change, as
  # `{ path, option }`.
  collectOptions =
    path: options:
    lib.concatLists (
      lib.mapAttrsToList (
        name: value:
        let
          optionPath = path ++ [ name ];
        in
        if lib.isOption value then
          lib.optional
            (
              (value.visible or true) != false
              && !(value.internal or false)
              && !(value.readOnly or false)
              && !lib.elem optionPath environmentOptions
            )
            {
              inherit value;
              path = optionPath;
            }
        else if lib.isAttrs value then
          collectOptions optionPath value
        else
          [ ]
      ) options
    );

  # The type of the option in the form, or `null` if the form cannot show the
  # option. `nullOr` of a type is that type.
  kindOf =
    property:
    let
      types' = lib.remove "null" (lib.toList (property.type or [ ]));
    in
    if property ? enum then
      if lib.all lib.isString property.enum then "enum" else null
    else if
      lib.length types' == 1
      && lib.elem (lib.head types') [
        "string"
        "integer"
        "boolean"
      ]
    then
      lib.head types'
    else
      null;

  # The number of items at the start that all `lists` have in common, at most
  # `limit`.
  commonLength =
    limit: lists:
    let
      first = lib.head lists;
      go =
        index:
        if index < limit && lib.all (list: lib.elemAt list index == lib.elemAt first index) lists then
          go (index + 1)
        else
          index;
    in
    go 0;

  integerProbes = [
    48151
    62342
    4815
    6234
    481
    623
    48
    62
    4
    6
  ];

  stringProbes = [
    "forge-probe-a"
    "forge-probe-b"
  ];

  escape = lib.replaceStrings [ "$" ] [ "$$" ];

  # The slot of an option in `argv`: the arguments that change when the option
  # changes. The probes give the arguments for each value. `null` if the
  # option has no slot.
  toSlot =
    { path, value }:
    let
      property = tryValue [
        (property'.type or null)
        (property'.enum or null)
        (property'.minimum or null)
        (property'.maximum or null)
        (property'.description or null)
      ] property';
      property' = (module-schema.optionsToSchema { value = value; }).properties.value;
      kind = if property == null then null else kindOf property;
      current = builtins.tryEval (
        let
          current' = lib.getAttrFromPath path command.config;
        in
        builtins.deepSeq current' current'
      );

      values =
        if kind == "boolean" then
          [
            true
            false
          ]
        else if kind == "enum" then
          property.enum
        else
          lib.take 2 (
            lib.filter (probe: value.type.check probe && probe != current.value) (
              if kind == "integer" then integerProbes else stringProbes
            )
          );
      results = map (probeArgv path) values;

      lists = [ argv ] ++ results;
      minLength = lib.foldl' lib.min (lib.length argv) (map lib.length results);
      prefix = commonLength minLength lists;
      suffix = commonLength (minLength - prefix) (map lib.reverseList lists);
      middle = list: lib.sublist prefix (lib.length list - prefix - suffix) list;

      template = map (arg: map escape (lib.splitString (toString (lib.head values)) arg)) (
        middle (lib.head results)
      );
      render = probe: map (lib.concatStringsSep (escape (toString probe))) template;

      isChoice = kind == "boolean" || kind == "enum";
    in
    if
      kind == null
      || !current.success
      || lib.length values < 2
      || lib.any (result: result == null) results
      || prefix < 1
    then
      null
    else if !isChoice && render (lib.elemAt values 1) != map escape (middle (lib.elemAt results 1)) then
      null
    else
      {
        type = if kind == "enum" then "string" else kind;
        default = current.value;
        description = property.description or "${lib.showOption path}.";
        enum = property.enum or null;
        minimum = property.minimum or null;
        maximum = property.maximum or null;
        start = prefix - 1;
        length = lib.length argv - prefix - suffix;
        baseline = map escape (middle argv);
        template = if isChoice then null else template;
        values =
          if isChoice then
            lib.listToAttrs (
              lib.zipListsWith (
                probe: result:
                lib.nameValuePair (if lib.isBool probe then lib.boolToString probe else probe) (
                  map escape (middle result)
                )
              ) values results
            )
          else
            null;
      };

  slots = lib.filter (item: item.slot != null) (
    map
      (candidate: {
        name = lib.showOption candidate.path;
        inherit (candidate) path;
        slot = toSlot candidate;
      })
      (
        collectOptions [ ] (
          removeAttrs command.options [
            "_module"
            "portable"
          ]
        )
      )
  );

  # Two options cannot change the same argument. An empty slot inserts
  # arguments; it conflicts only with a slot that contains its position.
  conflicts =
    a: b:
    let
      contains = slot: position: slot.start < position && position < slot.start + slot.length;
    in
    if a.length == 0 then
      contains b a.start
    else if b.length == 0 then
      contains a b.start
    else
      a.start < b.start + b.length && b.start < a.start + a.length;

  commandOptions = lib.listToAttrs (
    map (item: lib.nameValuePair item.name (item.slot // { flag = flagName item.path; })) (
      lib.filter (
        item: !lib.any (other: other.name != item.name && conflicts item.slot other.slot) slots
      ) slots
    )
  );

  toVariable =
    name: item:
    let
      option =
        lib.attrByPath item.option
          (throw "environment variable `${name}`: the command module has no option `${lib.showOption item.option}`.")
          command.options;
      schema = module-schema.optionsToSchema { value = option; };
      property = schema.properties.value;
      type =
        if property ? enum then
          "string"
        else if
          lib.elem (property.type or null) [
            "string"
            "integer"
            "boolean"
          ]
        then
          property.type
        else
          throw "environment variable `${name}`: option `${lib.showOption item.option}` must be a string, an integer, a boolean or an enum, not: ${option.type.description}";
      value = lib.getAttrFromPath item.option command.config;
    in
    {
      description = lib.mkDefault (property.description or "${lib.showOption item.option}.");
      inherit type;
      default = value;
      enum = property.enum or null;
      flag = (command.config.portable.flagFormat item.flag).option;
    };
in
{
  options.commandModule = {
    modules = mkOption {
      type = types.listOf types.deferredModule;
      default = [ ];
      description = ''
        Modules of the command line of the service.

        The modules must give `portable.argv`, for example with
        `forge/upstream/lib/modules/generic/command-line.nix` and
        `prefix = [ "portable" ]`. If this is not empty, the modules give
        `command` and `argv`.
      '';
      example = lib.literalExpression ''
        [
          ./_upstream/commands/cdxgen.nix
          {
            package = pkgs.cdxgen;
            port = config.app.parameters.port;
          }
        ]
      '';
    };

    environment = mkOption {
      type = types.attrsOf (
        types.submodule (
          { name, ... }:
          {
            options = {
              option = mkOption {
                type = types.listOf types.str;
                description = "Attribute path of the option in the command module.";
                example = [ "port" ];
              };

              flag = mkOption {
                type = types.str;
                default = lib.last config.commandModule.environment.${name}.option;
                defaultText = lib.literalExpression "lib.last option";
                description = ''
                  Name of the flag in `portable.flags` that gets the value of
                  the option.
                '';
                example = "server-port";
              };
            };
          }
        )
      );
      default = { };
      description = ''
        Options of the command module that the user of a built service can
        change.

        The attribute name is the name of an environment variable. The
        variable is public, and its flag replaces the flag of the option in
        `argv`. The option must be a string, an integer, a boolean or an
        enum.
      '';
      example = {
        PORT = {
          option = [ "port" ];
        };
      };
    };
  };

  options.commandOptions = mkOption {
    internal = true;
    readOnly = true;
    type = types.attrsOf types.anything;
    default =
      let
        moduleArgv = map escape (lib.tail argv);
      in
      if cfg.modules == [ ] then
        { }
      else if lib.take (lib.length moduleArgv) config.argv != moduleArgv then
        throw "commandModule: `argv` must start with the arguments of `commandModule.modules`, because `commandOptions` gives their positions."
      else
        commandOptions;
    description = ''
      Options of `commandModule.modules` that the user of a built service can
      change, with the arguments that each option gives. The attribute name is
      the path of the option.

      `flag` is the flag that sets the option in a built service (see
      `flag-name.nix`). `start` and `length` give the arguments in `argv` that
      the option changes, and `baseline` contains these arguments. `template` (for a
      string or an integer) contains the arguments as lists of parts, with the
      value between the parts. `values` (for a boolean or an enum) contains the
      arguments for each value.

      `argv` can have more arguments after the arguments of the module.
    '';
  };

  options.publicOptions = mkOption {
    internal = true;
    readOnly = true;
    type = types.attrsOf types.anything;
    default = lib.mapAttrs (
      _: option:
      removeAttrs option [
        "start"
        "length"
        "baseline"
        "template"
        "values"
      ]
    ) config.commandOptions;
    description = ''
      `commandOptions` without the arguments: the flag, type, default,
      description, enum, minimum and maximum of each option.
    '';
  };

  config = lib.mkIf (cfg.modules != [ ]) {
    command = lib.head argv;
    # `argv` of the module is not shell syntax. Thus, `$` is literal.
    argv = map escape (lib.tail argv);
    environment = lib.mapAttrs toVariable cfg.environment;
  };
}
