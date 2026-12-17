# Shared by the merge guard and finish.sh. Source this file from a POSIX shell.

# A current ledger returns its object IDs for Git to validate. Legacy ledgers
# still validate record structure, without requiring objects from old checkouts.
ledger_state() {
  LC_ALL=C awk '
    function sha(s) { return length(s) >= 7 && length(s) <= 64 && s ~ /^[0-9a-f]+$/ }
    function invalid(s) {
      bad = bad (bad == "" ? "" : " | ") s
    }
    function reset() {
      review = waived = count = found = n = 0
      bad = verified = ""
      split("", open); split("", order); split("", fixes)
    }
    function counts() {
      if (review && found != count)
        invalid("review expected " count " findings but recorded " found)
    }
    function legacy_count(s,   total, n_axes, axis) {
      s = tolower(s)
      if (s ~ /^[0-9]+ findings?([[:space:][:punct:]]|$)/) return s + 0
      while (match(s, /(^|[.;,|][ \t]+)(standards|spec|code review):?[ \t]+[0-9]+/)) {
        axis = substr(s, RSTART, RLENGTH)
        sub(/^.*[ \t]/, "", axis)
        total += axis
        n_axes++
        s = substr(s, RSTART + RLENGTH)
      }
      return n_axes ? total : -1
    }
    /^created([[:space:]]|$)/ {
      reset()
      strict = 0
      base = $2
      if ($0 !~ /^created [0-9a-f]+$/ || !sha(base)) invalid("created record: " $0)
      next
    }
    /^verification required$/ {
      if (strict) invalid("repeated verification requirement")
      else if (!sha(base)) invalid("verification requirement without a valid created record")
      else {
        reset()
        strict = 1
      }
      next
    }
    /^waived([[:space:]:]|$)/ {
      verified = ""
      text = substr($0, 10, length($0) - 10)
      if ($0 ~ /^waived: "([^"\\]|\\["\\])+"$/ && text ~ /[^[:space:]]/) waived = 1
      else invalid("waiver: " $0)
      next
    }
    /^review([[:space:]:]|$)/ {
      counts()
      verified = ""
      summary = substr($0, index($0, ": ") + 2)
      if ($0 ~ /^review [0-9a-f]+ (0|[1-9][0-9]*): [^[:space:]]/ && sha($2)) {
        review = $2
        count = $3 + 0
        if (legacy_count(summary) != count) invalid("review count disagrees with its summary: " $0)
      } else if (!strict && $0 ~ /^review [0-9a-f]+: [^[:space:]]/ && sha(substr($2, 1, length($2) - 1))) {
        count = legacy_count(summary)
        if (count < 0) invalid("review summary: " $0)
        else review = substr($2, 1, length($2) - 1)
      } else invalid("review record: " $0)
      found = 0
      next
    }
    /^finding [SPC][1-9][0-9]*: [^[:space:]]/ {
      verified = ""
      id = substr($2, 1, length($2) - 1)
      if (!review || (id in open)) invalid("finding must follow its review and have a unique id: " $0)
      else {
        order[++n] = id
        open[id] = 1
        found++
      }
      next
    }
    /^[-*> \t]*[Ff][Ii][Nn][Dd][Ii][Nn][Gg]/ {
      invalid("finding record: " $0)
      next
    }
    /^[^[:space:]]+ (fixed|refuted|escalated)([[:space:]]|:|$)/ {
      verified = ""
      if ($0 !~ /^[SPC][1-9][0-9]* (fixed|refuted|escalated): [^[:space:]]/) {
        invalid("disposition: " $0)
        next
      }
      if (!($1 in open)) next
      if ($2 == "refuted:" && $0 !~ /refuted: (style, [^[:space:]]|.*("[^"]+"|`[^`]+`))/) {
        invalid("refutation evidence: " $0)
        next
      }
      open[$1] = $2 == "escalated:" ? 2 : 0
      fixing_commit = $3
      sub(/,$/, "", fixing_commit)
      fixes[$1] = $2 == "fixed:" && sha(fixing_commit) ? fixing_commit : ""
      next
    }
    /^verified([[:space:]:]|$)/ {
      if ($0 !~ /^verified [0-9a-f]+$/ || (length($2) != 40 && length($2) != 64))
        invalid("verified tree: " $0)
      else verified = $2
      next
    }
    tolower($0) ~ /^[-*> \t]*(created|review|verified|waived|verification)([[:space:]:]|$)/ {
      invalid($0)
    }
    END {
      if (!waived) counts()
      if (bad != "") { print "malformed ledger evidence: " bad; exit }
      if (!waived && !review) { print "no review"; exit }
      if (!sha(base)) { print "no valid created record"; exit }
      if (!waived) {
        for (s = 1; s <= 2; s++) {
          ids = ""
          for (k = 1; k <= n; k++) if (open[order[k]] == s) ids = ids (ids == "" ? "" : ", ") order[k]
          if (ids == "") continue
          out = out (out == "" ? "" : " and ") (s == 1 ? "findings without a disposition: " : "escalated findings without a fixed or refuted answer: ") ids
        }
      }
      if (out != "") print out
      else if (strict && verified == "") print "no verified tree for the current review or waiver"
      else if (strict || verified != "") {
        out = "verify " base " " (waived ? "-" : review) " " verified
        if (!waived) for (id in fixes) if (fixes[id] != "") out = out " " fixes[id]
        print out
      }
    }
  ' "$1"
}

# Verify the tree of the ref being shipped. A reviewed commit can be followed
# by reviewed fixes. The recorded verification binds their final tree.
verify_tree() {
  verify_dir=$1 verify_ref=$2
  set -- $3
  verified_tree=$(git -C "$verify_dir" rev-parse --verify -q --end-of-options "$verify_ref^{tree}") || {
    printf '%s' "no Git tree for $verify_ref"
    return 0
  }
  if [ "$3" != "$verified_tree" ]; then
    printf '%s' "verified tree is stale for $verify_ref"
    return 0
  fi
  if ! git -C "$verify_dir" rev-parse --verify -q --end-of-options "$1^{commit}" >/dev/null; then
    printf '%s' "a created record without a valid commit"
    return 0
  fi
  if [ "$2" != - ] && ! git -C "$verify_dir" merge-base --is-ancestor "$2" "$verify_ref" 2>/dev/null; then
    printf '%s' "a review commit outside the history of $verify_ref"
    return 0
  fi
  shift 3
  for fix do
    if ! git -C "$verify_dir" merge-base --is-ancestor "$fix" "$verify_ref" 2>/dev/null; then
      printf '%s' "a disposition commit outside the history of $verify_ref"
      return 0
    fi
  done
}
