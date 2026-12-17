#!/bin/sh
# Tests hooks/context-check.sh against synthetic transcripts.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export TMPDIR="$work/"
t="$work/t.jsonl"
fail=0 pass=0

# An assistant entry with the given sidechain flag and cache-read tokens. Its text
# quotes a usage key, which the hook must not mistake for the real one.
reply() {
  printf '{"type":"assistant","isSidechain":%s,"message":{"content":[{"type":"text","text":"\\"input_tokens\\":999999"}],"usage":{"input_tokens":2,"cache_creation_input_tokens":1000,"cache_read_input_tokens":%s,"output_tokens":5,"cache_creation":{"ephemeral_1h_input_tokens":1000}}}}\n' "$1" "$2" >>"$t"
}

session=s1
# expect <name> <pattern or "silent">
expect() {
  out=$(printf '{"session_id":"%s","transcript_path":"%s","hook_event_name":"PostToolUse"}' "$session" "$t" | sh "$root/hooks/context-check.sh")
  case "$2" in
    silent) [ -z "$out" ] && ok=1 || ok=0 ;;
    *) case "$out" in *"$2"*) ok=1 ;; *) ok=0 ;; esac ;;
  esac
  if [ "$ok" -eq 1 ]; then echo "ok   $1"; pass=$((pass + 1)); else echo "FAIL $1: $out"; fail=$((fail + 1)); fi
}

reply false 40000;  expect "41k is silent" silent
reply false 104000; expect "105k sends the soft note" "about 105k tokens, and answers get worse"
expect "105k again is silent" silent
reply true 190000;  expect "a sidechain entry is ignored" silent
reply false 141000; expect "142k sends the hard note" "about 142k tokens, past the point"
expect "142k again is silent" silent
reply false 30000;  expect "after /compact, 31k is silent" silent
reply false 110000; expect "111k after /compact sends the soft note again" "about 111k tokens"

# A Codex event with lifetime and cached counts that would give false alarms.
codex_reply() {
  printf '{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":900000},"last_token_usage":{"input_tokens":%s,"cached_input_tokens":90000}}}}\n' "$1" >>"$t"
}

session=s2
: >"$t"
codex_reply 99999;  expect "Codex stays silent below 100k, ignoring cache and lifetime totals" silent
codex_reply 100000; expect "Codex sends the soft note at 100k" "about 100k tokens, and answers get worse"
codex_reply 139999; expect "Codex stays silent in the same band" silent
codex_reply 140000; expect "Codex sends the hard note at 140k" "about 140k tokens, past the point"
expect "Codex sends its hard note once" silent
printf '%s\n' '{"ordinal":20,"type":"compacted","payload":{}}' >>"$t"
expect "Codex compaction clears the old warning band" silent
codex_reply 30000;  expect "Codex stays silent with a fresh 30k count" silent
codex_reply 110000; expect "Codex can warn again after compaction" "about 110k tokens"
printf '%s\n' '{"ordinal":35,"type":"compacted","payload":{}}' >>"$t"
codex_reply 110000; expect "Codex warns in the same band in the new context" "about 110k tokens"
expect "Codex sends the new context warning once" silent

session=s3
: >"$t"
for invalid in '"150000"' -150000 150000.5 null; do
  codex_reply "$invalid"; expect "Codex ignores invalid input count $invalid" silent
done
printf '%s\n' '{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{}}}}' >>"$t"
expect "Codex ignores a missing input count" silent
printf '%s\n' '{"type":"response_item","payload":{"type":"message","role":"assistant","text":"last_token_usage input_tokens 150000"}}' >>"$t"
expect "Codex ignores lookalike data from a response item" silent

codex_reply 150000
for event in Stop PreCompact; do
  out=$(printf '{"session_id":"%s","transcript_path":"%s","hook_event_name":"%s"}' "$event" "$t" "$event" | sh "$root/hooks/context-check.sh" --notify)
  case "$out" in
    '{"systemMessage":"Keel context is about 150k tokens.'*'keel:handoff'*)
      echo "ok   Codex $event returns a user-visible handoff warning"; pass=$((pass + 1));;
    *) echo "FAIL Codex $event warning: $out"; fail=$((fail + 1));;
  esac
done

request=$(printf '{"session_id":"concurrent","transcript_path":"%s","hook_event_name":"PostToolUse"}' "$t")
for call in 1 2 3 4 5 6 7 8 9 10 11 12; do
  printf '%s' "$request" | sh "$root/hooks/context-check.sh" --notify >"$work/warning-$call" &
done
wait
warnings=$(grep -l 'Keel context is about 150k tokens' "$work"/warning-* | wc -l)
if [ "$warnings" -eq 1 ]; then
  echo "ok   parallel Codex tool completions emit one warning"; pass=$((pass + 1))
else
  echo "FAIL parallel Codex tool completions emitted $warnings warnings"; fail=$((fail + 1))
fi

out=$(printf '{"session_id":"s5","transcript_path":"/nope"}' | sh "$root/hooks/context-check.sh"; echo "exit $?")
[ "$out" = "exit 0" ] && { echo "ok   a missing transcript is silent, exit 0"; pass=$((pass + 1)); } || { echo "FAIL missing transcript: $out"; fail=$((fail + 1)); }
out=$(echo 'not json' | sh "$root/hooks/context-check.sh"; echo "exit $?")
[ "$out" = "exit 0" ] && { echo "ok   bad input is silent, exit 0"; pass=$((pass + 1)); } || { echo "FAIL bad input: $out"; fail=$((fail + 1)); }

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
