# Postal: register the jail's harness as a launch (postal SL-004, DEC-014).
# postal-launch comes from the launching PATH, as zmx does for the zmx state
# relay; agents/ takes no postal input.
{
  combinators,
  harness, # "claude", "codex" or "pi": the name the broker records
}: let
  jailDir = "/run/postal";
in {
  inherit jailDir;
  options = with combinators; [
    (add-runtime ''
      if ! command -v postal-launch > /dev/null; then
        printf 'postal: postal-launch not found; no messaging\n' >&2
      elif postal_out=$(postal-launch ${harness} --jail-path ${jailDir}); then
        postal_socket=''' postal_run=''' postal_dir='''
        while IFS= read -r postal_line; do
          case $postal_line in
            POSTAL_SOCKET=*) postal_socket=''${postal_line#*=} ;;
            POSTAL_RUN=*) postal_run=''${postal_line#*=} ;;
            POSTAL_LAUNCH_DIR=*) postal_dir=''${postal_line#*=} ;;
          esac
        done <<< "$postal_out"
        if [ -z "$postal_socket" ] || [ -z "$postal_run" ] || [ -z "$postal_dir" ]; then
          printf 'postal: postal-launch gave no complete result; no messaging\n' >&2
        elif [ ! -d "$postal_dir" ]; then
          printf 'postal: launch directory %s is missing; no messaging\n' "$postal_dir" >&2
        else
          RUNTIME_ARGS+=(--ro-bind-try "$postal_dir" ${jailDir})
          RUNTIME_ARGS+=(--setenv POSTAL_SOCKET "$postal_socket" --setenv POSTAL_RUN "$postal_run")
        fi
      fi
    '')
  ];
}
