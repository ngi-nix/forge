# Shell code which generates a secret into `file` with its `generator`, if the
# file is missing or empty.
{
  secret,
  file,
}:
''
  if [ ! -s ${file} ]; then
    echo "Generating secret ${file}"
    umask 077
    mkdir -p ${dirOf file} || exit 1
    tmp=$(mktemp ${dirOf file}/.${secret.result.name}.XXXXXX) || exit 1
    # Without the trailing newline, as the default value.
    value=$(${secret.result.generateScript}) || { rm -f "$tmp"; exit 1; }
    printf '%s' "$value" > "$tmp" || exit 1
    if [ ! -s "$tmp" ]; then
      rm -f "$tmp"
      echo "Generated secret ${file} is empty" >&2
      exit 1
    fi
    mv "$tmp" ${file} || exit 1
  fi
''
