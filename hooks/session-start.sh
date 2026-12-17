#!/bin/sh
# keel SessionStart hook: prints the flow map, then one line per in-flight spec.
# Plain stdout reaches the model's context. Always exits 0: a hook never breaks a session.
set -eu

main() {
  here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
  plugin_root=${CLAUDE_PLUGIN_ROOT:-$(dirname -- "$here")}
  project=${CLAUDE_PROJECT_DIR:-$PWD}

  cat "$plugin_root/hooks/flow.md"
  state_reader=$plugin_root/skills/build/ticket-state.sh
  [ -f "$state_reader" ] || state_reader=$here/ticket-state.sh

  for spec in "$project"/docs/specs/*/spec.md; do
    [ -f "$spec" ] || continue
    status=$(header_status "$spec")
    case "$status" in
      approved|building) ;;
      *) continue ;;
    esac
    dir=$(dirname -- "$spec")
    slug=$(basename -- "$dir")
    report=$(sh "$state_reader" "$spec") || continue
    read -r action done_count total _ <<EOF
$report
EOF
    skill_prefix=keel:
    case "$action" in
      write-tickets) next="Break the plan into tasks with ${skill_prefix}tickets." ;;
      repair-tickets) next="Write the remaining approved tasks with ${skill_prefix}tickets." ;;
      check-tickets) next="Check the approved task list with ${skill_prefix}tickets." ;;
      build) next="Continue building with ${skill_prefix}build." ;;
      blocked) next="Resolve the open decisions with ${skill_prefix}build." ;;
      review) next="Check review and test evidence with ${skill_prefix}build." ;;
      *) continue ;;
    esac
    printf '\nIn flight: %s (%s/%s tasks complete). %s\n' "$slug" "$done_count" "$total" "$next"
  done
}

# First "Status:" header line, value lowercased, markdown bold tolerated.
header_status() {
  sed -n 's/^\**Status:\**[[:space:]]*\([A-Za-z-]*\).*/\1/p' "$1" | head -n 1 | tr 'A-Z' 'a-z'
}

main "$@" || true
exit 0
