# The parser of command lines for the usage specs of `process.usageSpec`.
#
# The value of a command line is an attribute set for each command. The name
# of a flag is its name (`--long` or `-s`), the name of a positional argument
# is `<name>`, and the name `command` contains the subcommand as
# `{ <name> = <value>; }`. A flag without a value is `true`, or the number of
# times if the flag can occur more than one time. A flag or an argument that
# can occur more than one time has a list of values. A global flag can occur
# after a subcommand. Its value is in the value of the command that has the
# flag.
#
# The form of the command line in `ui/forms/forge-config-form.ts` gets its
# value from `process.argvValue`, and writes the arguments of a value.
{ lib }:
let
  # The fields of a usage spec can be `null`.
  orEmpty = empty: value: if value == null then empty else value;
  isTrue = value: value == true;

  flagsOf = command: orEmpty [ ] (command.flags or null);
  argsOf = command: orEmpty [ ] (command.args or null);
  subcommandsOf = command: orEmpty { } (command.subcommands or null);

  flagName =
    flag:
    let
      long = orEmpty [ ] (flag.long or null);
    in
    if long != [ ] then "--${lib.head long}" else "-${lib.head flag.short}";

  argName = arg: "<${arg.name}>";

  hasName =
    flag: name:
    lib.any (long: name == "--${long}") (orEmpty [ ] (flag.long or null))
    || lib.any (short: name == "-${short}") (orEmpty [ ] (flag.short or null));

  subcommandName =
    command: token:
    let
      subcommands = subcommandsOf command;
    in
    lib.findFirst (
      name:
      let
        sub = subcommands.${name};
      in
      lib.elem token (
        [ name ] ++ orEmpty [ ] (sub.aliases or null) ++ orEmpty [ ] (sub.hidden_aliases or null)
      )
    ) null (lib.attrNames subcommands);

  last = list: lib.elemAt list (lib.length list - 1);

  updateAt = index: f: lib.imap0 (i: item: if i == index then f item else item);
in
rec {
  # The value of the arguments `argv` for the command `command` of a usage
  # spec, and the problems of the arguments, as `{ value; errors; }`.
  parseCommandLine =
    command: argv:
    let
      # `levels` starts with the outermost command. A level has the value of
      # its command, and the number of its positional arguments.
      level = command: name: {
        inherit command name;
        value = { };
        args = 0;
      };

      # The flag of the innermost command, or a global flag of a command that
      # contains it, as `{ flag; index; }`.
      findFlag =
        levels: name:
        let
          top = lib.length levels - 1;
          flagAt =
            index:
            lib.findFirst (flag: (index == top || isTrue (flag.global or null)) && hasName flag name) null (
              flagsOf (lib.elemAt levels index).command
            );
          index = lib.findFirst (index: flagAt index != null) null (lib.reverseList (lib.range 0 top));
        in
        if index == null then
          null
        else
          {
            flag = flagAt index;
            inherit index;
          };

      setFlag =
        state: found: item:
        let
          inherit (found) flag;
          key = flagName flag;
          many = isTrue (flag.var or null) || isTrue (flag.count or null);
        in
        state
        // {
          levels = updateAt found.index (
            level:
            level
            // {
              value = level.value // {
                ${key} =
                  if flag.arg or null == null then
                    if isTrue (flag.count or null) then (level.value.${key} or 0) + 1 else true
                  else if many then
                    (level.value.${key} or [ ]) ++ [ item ]
                  else
                    item;
              };
            }
          ) state.levels;
        };

      step =
        state: token:
        let
          top = last state.levels;
          long = lib.hasPrefix "--" token;
          split = builtins.match "(--[^=]*)=(.*)" token;
          short = !long && lib.stringLength token > 2;
          name =
            if split != null then
              lib.head split
            else if short then
              lib.substring 0 2 token
            else
              token;
          inline =
            if split != null then
              lib.elemAt split 1
            else if short then
              lib.removePrefix "=" (lib.substring 2 (-1) token)
            else
              null;
          found = findFlag state.levels name;
          sub = if state.positional || top.args > 0 then null else subcommandName top.command token;
          args = argsOf top.command;
          arg = if args == [ ] then null else lib.elemAt args (lib.min top.args (lib.length args - 1));
          many = isTrue (arg.var or null);
          error = message: state // { errors = state.errors ++ [ message ]; };
        in
        # A flag with a value takes the next argument, if the value is not in
        # the flag, as in `--name=value` or `-nvalue`.
        if state.pending != null then
          setFlag (state // { pending = null; }) state.pending token
        else if !state.positional && token == "--" then
          state // { positional = true; }
        else if !state.positional && lib.hasPrefix "-" token && token != "-" then
          if found == null || (found.flag.arg or null == null && inline != null) then
            error "unknown flag `${token}`"
          else if found.flag.arg or null == null || inline != null then
            setFlag state found inline
          else
            state
            // {
              pending = found // {
                inherit token;
              };
            }
        else if sub != null then
          state // { levels = state.levels ++ [ (level (subcommandsOf top.command).${sub} sub) ]; }
        else if arg != null && (top.args < lib.length args || many) then
          state
          // {
            levels = updateAt (lib.length state.levels - 1) (
              level:
              level
              // {
                args = level.args + 1;
                value = level.value // {
                  ${argName arg} = if many then (level.value.${argName arg} or [ ]) ++ [ token ] else token;
                };
              }
            ) state.levels;
          }
        else
          error "unknown argument `${token}`";

      result = lib.foldl' step {
        levels = [ (level command null) ];
        positional = false;
        pending = null;
        errors = [ ];
      } argv;

      # The value of the command of the first level, with the values of its
      # subcommands.
      nest =
        levels:
        (lib.head levels).value
        // lib.optionalAttrs (lib.length levels > 1) {
          command.${(lib.elemAt levels 1).name} = nest (lib.tail levels);
        };

      missing = lib.concatMap (
        level:
        map (arg: "no value for `${argName arg}`") (
          lib.filter (arg: isTrue (arg.required or null) && !(level.value ? ${argName arg})) (
            argsOf level.command
          )
        )
      ) result.levels;

      innermost = (last result.levels).command;
    in
    {
      value = nest result.levels;
      errors =
        result.errors
        ++ lib.optional (result.pending != null) "the flag `${result.pending.token}` has no value"
        ++ missing
        ++ lib.optional (
          isTrue (innermost.subcommand_required or null) && subcommandsOf innermost != { }
        ) "no subcommand";
    };

  # The names of the subcommands in the value of a command line, for example
  # `[ "server" ]`.
  usageSubcommands =
    value:
    if value ? command then
      let
        name = lib.head (lib.attrNames value.command);
      in
      [ name ] ++ usageSubcommands value.command.${name}
    else
      [ ];
}
