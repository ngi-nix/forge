# The flag of a command line option or of a field of a configuration file, from
# its attribute path. Each name changes to kebab case (`singleNode` and
# `single_node` give `single-node`), and a `.` joins the names. For example,
# `[ "s3_api" "s3_region" ]` gives `--s3-api.s3-region`.
lib: path:
let
  kebab =
    name:
    lib.concatMapStrings (
      char:
      if char == "_" then
        "-"
      else if lib.toLower char != char then
        "-" + lib.toLower char
      else
        char
    ) (lib.stringToCharacters name);
in
"--" + lib.concatMapStringsSep "." kebab path
