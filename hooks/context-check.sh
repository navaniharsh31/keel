#!/bin/sh
# keel context check: reads the current input size from the session transcript
# and, once per band per session, tells the agent to offer a fresh session.
# Quality drops with length (context rot), so the bands are absolute token
# counts, not a share of the window. Silent below the first band. Always exits 0.
set -eu

soft=${KEEL_CONTEXT_SOFT:-100000}
hard=${KEEL_CONTEXT_HARD:-140000}

main() {
  input=$(cat)
  notify=${1:-}
  if [ "$notify" = --notify ] && [ -n "$(json_field agent_id)" ]; then
    return 0
  fi
  transcript=$(json_field transcript_path)
  session=$(json_field session_id)
  event=$(json_field hook_event_name)
  [ -f "$transcript" ] || return 0

  state="${TMPDIR:-/tmp}/keel-context-$(printf '%s' "$session" | tr -cd 'A-Za-z0-9-')"
  # Parallel tool completions share a warning band. Only one reads and updates it.
  lock="$state.lock"
  mkdir "$lock" 2>/dev/null || return 0
  trap 'rmdir "$lock"' EXIT
  trap 'exit 0' HUP INT TERM

  measurement=$(tail -n 400 "$transcript" | codex_context_tokens)
  used=${measurement%%|*}
  window=${measurement#*|}
  [ -n "$used" ] || used=$(context_tokens "$transcript")
  [ -n "$used" ] || return 0

  band=0
  [ "$used" -ge "$soft" ] && band=1
  [ "$used" -ge "$hard" ] && band=2

  previous_band=0 previous_window=
  if [ -f "$state" ]; then
    IFS=' ' read -r previous_band previous_window <"$state" || true
  fi
  last=${previous_band:-0}
  # The ordinal may scroll out of the bounded transcript scan. Keep it in the
  # marker so another compaction can re-arm even if the first reading is high.
  window=${window:-$previous_window}
  [ "$window" = "$previous_window" ] || last=0
  if [ "$band" != "$previous_band" ] || [ "$window" != "$previous_window" ]; then
    printf '%s%s\n' "$band" "${window:+ $window}" >"$state"
  fi
  [ "$band" -gt "$last" ] || return 0

  k=$((used / 1000))
  if [ "$band" -eq 1 ]; then
    note="keel context note: this session holds about ${k}k tokens, and answers get worse as context grows. Don't stop mid-step. At the next boundary (a gate answered, a phase finished, a build's finish question), tell the user in one line and offer a fresh session: call the Skill tool with \\\"keel:handoff\\\", which saves what a new session needs and prints the prompt to start it with. Inside keel:build, keep going: the build resumes from its spec and branch."
  else
    note="keel context note: this session holds about ${k}k tokens, past the point where a fresh session does better work. Finish the current step, then call the Skill tool with \\\"keel:handoff\\\" and tell the user to start a new session with the prompt it prints (or /compact, if they would rather stay). Inside keel:build, keep going: the build resumes from its spec and branch."
  fi
  notice="Keel context is about ${k}k tokens. Ask for keel:handoff to save progress for a fresh chat."
  if [ "$event" = Stop ] || [ "$event" = PreCompact ]; then
    printf '{"systemMessage":"%s"}\n' "$notice"
  elif [ "$notify" = --notify ]; then
    printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"%s","additionalContext":"%s"}}\n' "$notice" "$event" "$note"
  else
    printf '{"hookSpecificOutput":{"hookEventName":"%s","additionalContext":"%s"}}\n' "$event" "$note"
  fi
}

# The value of a top-level string field in the hook's JSON input.
json_field() {
  printf '%s' "$input" | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -n 1
}

# Codex already includes cached tokens in the request total. Ignore lifetime
# usage and restart the warning bands at the compaction record.
codex_context_tokens() {
  LC_ALL=C awk '
    /"type"[[:space:]]*:[[:space:]]*"compacted"[[:space:]]*,[[:space:]]*"payload"/ {
      used = "0"
      if (match($0, /"ordinal"[[:space:]]*:[[:space:]]*[0-9]+/)) {
        window = substr($0, RSTART, RLENGTH)
        gsub(/[^0-9]/, "", window)
      }
    }
    /"type"[[:space:]]*:[[:space:]]*"event_msg"[[:space:]]*,[[:space:]]*"payload"[[:space:]]*:[[:space:]]*[{][[:space:]]*"type"[[:space:]]*:[[:space:]]*"token_count"/ {
      if (!match($0, /"last_token_usage"[[:space:]]*:[[:space:]]*[{][^{}]*[}]/)) next
      usage = substr($0, RSTART, RLENGTH)
      if (!match(usage, /"input_tokens"[[:space:]]*:[[:space:]]*(0|[1-9][0-9]*)[[:space:]]*[,}]/)) next
      used = substr(usage, RSTART, RLENGTH)
      gsub(/[^0-9]/, "", used)
    }
    END { if (used != "") printf "%s|%s\n", used, window }
  '
}

# Claude Code reports input, cache creation, and cache reads separately.
context_tokens() {
  line=$(tail -n 400 "$1" | grep '"type":"assistant"' | grep '"usage"' | grep -v '"isSidechain":true' | tail -n 1)
  [ -n "$line" ] || return 0
  usage=$(printf '%s' "$line" | sed 's/.*"usage":{//')
  sum=0
  for key in input_tokens cache_creation_input_tokens cache_read_input_tokens; do
    n=$(printf '%s' "$usage" | sed -n "s/^[^{}]*\"$key\":\([0-9]*\).*/\1/p" | head -n 1)
    sum=$((sum + ${n:-0}))
  done
  echo "$sum"
}

main "$@" || true
exit 0
