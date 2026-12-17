#!/bin/sh
# keel merge guard: a PreToolUse hook on Bash. It finds the branches a command would
# merge (git merge, git pull, gh pr merge), delete (git branch -d/-D/--delete) or push
# (git push, gh pr create), and denies the command when one of them has a ledger
# (<git common dir>/keel/<branch>) without complete review evidence for the
# branch's verified tree. See skills/review/LEDGER.md for the append-only format.
# It backstops skipped steps, not an adversary: branches without a ledger, every other
# command and any parse failure pass, and it always exits 0, because a hook never
# breaks a session.
set -eu

tab=$(printf '\t')

main() {
  input=$(cat)
  case "$input" in *git*|*gh*) ;; *) return 0 ;; esac
  dir=$PWD
  missing=""
  seen=""
  moved=""
  records=$(printf '%s\n' "$input" | parse) || return 0
  while IFS="$tab" read -r kind a b; do
    [ -n "$kind" ] || continue
    [ "$kind" = cd ] && { dir=$(resolve "$dir" "$a"); continue; }
    gdir=$(resolve "$dir" "$a")
    case "$kind" in
      ref) check "$gdir" "$(branch_of "$gdir" "$b")" "$b" ;;
      into)
        t=$(branch_of "$gdir" "$b")
        [ "$t" = "$(current "$gdir")" ] || check "$gdir" "$t"
        ;;
      cur)
        t=$(current "$gdir")
        case "$b" in
          HEAD[~^]*) check "$gdir" "$t" "refs/heads/$t${b#HEAD}" ;;
          @[~^]*) check "$gdir" "$t" "refs/heads/$t${b#@}" ;;
          *) check "$gdir" "$t" ;;
        esac
        ;;
      all) check_all "$gdir" ;;
      nb) move "$gdir" "$b" ;;
      co)
        case "$b" in '@{-'*) t=$(branch_of "$gdir" "$b") ;; *) t=$b ;; esac
        if git -C "$gdir" show-ref --verify -q "refs/heads/$t" 2>/dev/null ||
          [ -n "$(git -C "$gdir" for-each-ref --count=1 "refs/remotes/*/$t" 2>/dev/null)" ]; then
          move "$gdir" "$t"
        elif git -C "$gdir" rev-parse --verify -q "$b^{commit}" >/dev/null 2>&1; then
          move "$gdir" ""
        fi
        ;;
    esac
  done <<EOF
$records
EOF
  [ -n "$missing" ] || return 0
  reason="keel merge guard: ${missing}. Run keel:review, record dispositions and verify the checked tree (skills/review/LEDGER.md). A waived: line is only for the user's own words."
  reason=$(printf '%s' "$reason" | tr -d '\000-\037' | sed 's/\\/\\\\/g; s/"/\\"/g')
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$reason"
}

# resolve <base dir> <dir>: <dir> made absolute against <base dir>.
resolve() {
  case "$2" in
    /*) printf '%s' "$2" ;;
    "~") printf '%s' "$HOME" ;;
    "~/"*) printf '%s/%s' "$HOME" "${2#\~/}" ;;
    *) printf '%s/%s' "$1" "$2" ;;
  esac
}

# top <dir>: the worktree <dir> is in, the key for branch moves earlier in the command.
top() { git -C "$1" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$1"; }

# moved_at <dir> <field>: field 2 (current) or 3 (previous) of the latest move in <dir>.
moved_at() {
  [ -n "$moved" ] || return 1
  printf '%s' "$moved" | awk -F "$tab" -v k="$(top "$1")" -v f="$2" '$1 == k { v = $f; hit = 1 } END { if (hit) print v; exit !hit }'
}

# move <dir> <branch>: a checkout or switch earlier in the command puts <dir> on <branch>.
move() {
  mv_prev=$(current "$1")
  moved="$moved$(top "$1")$tab$2$tab$mv_prev
"
}

# current <dir>: the branch <dir> is on at this point of the command.
current() {
  moved_at "$1" 2 || git -C "$1" symbolic-ref --short -q HEAD 2>/dev/null || true
}

# branch_of <dir> <ref>: the local branch a ref names: @{-N} resolved, <remote>/ dropped.
branch_of() {
  case "$2" in
    '@{-1}') moved_at "$1" 3 && return 0 ;;
  esac
  case "$2" in
    '@{-'*'}') git -C "$1" rev-parse --symbolic-full-name "$2" 2>/dev/null | sed 's#^refs/heads/##' ; return 0 ;;
  esac
  case "$2" in
    refs/heads/*) printf '%s' "${2#refs/heads/}"; return 0 ;;
    refs/remotes/*) set -- "$1" "${2#refs/remotes/}" ;;
  esac
  bo_first=${2%%/*}
  if [ "$bo_first" != "$2" ] && git -C "$1" remote 2>/dev/null | grep -qxF -- "$bo_first"; then
    printf '%s' "${2#*/}"
  else
    printf '%s' "$2"
  fi
}

# check_all <dir>: checks every local branch that has a ledger (git push --all/--mirror).
check_all() {
  ca_common=$(git -C "$1" rev-parse --git-common-dir 2>/dev/null) || return 0
  case "$ca_common" in /*) ;; *) ca_common="$1/$ca_common" ;; esac
  [ -d "$ca_common/keel" ] || return 0
  ca_list=$(find "$ca_common/keel" -type f 2>/dev/null) || return 0
  ca_ifs=$IFS
  IFS='
'
  for ca_f in $ca_list; do
    IFS=$ca_ifs
    ca_b=${ca_f#"$ca_common/keel/"}
    git -C "$1" show-ref --verify -q "refs/heads/$ca_b" 2>/dev/null && check "$1" "$ca_b"
  done
  IFS=$ca_ifs
}

# check <dir> <branch> [<ref>]: adds what the ledger is missing to $missing.
check() {
  case "$2" in ''|/*|-*|*..*) return 0 ;; esac
  common=$(git -C "$1" rev-parse --git-common-dir 2>/dev/null) || return 0
  [ -n "$common" ] || return 0
  case "$common" in /*) ;; *) common="$1/$common" ;; esac
  ledger="$common/keel/$2"
  [ -f "$ledger" ] || return 0
  ref=${3:-refs/heads/$2}
  case "$ref" in -|'@{-'*) ref="refs/heads/$2" ;; esac
  key=$(CDPATH= cd -- "$common" 2>/dev/null && pwd -P)"|$2|$ref"
  case "$seen" in *"<$key>"*) return 0 ;; esac
  seen="$seen<$key>"
  what=$(ledger_state "$ledger") || what="an unreadable ledger"
  case "$what" in
    "verify "*) what=$(verify_tree "$1" "$ref" "${what#verify }") ;;
  esac
  [ -n "$what" ] || return 0
  [ -n "$missing" ] && missing="$missing; "
  missing="$missing$2 has $what"
}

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

# Reads the hook JSON on stdin and prints one record per directory change or branch:
#   cd<TAB><dir>              the command (or the hook's cwd) moves to <dir>
#   ref<TAB><git -C><TAB><b>  a git merge, branch delete, push or gh pr names branch <b>
#   into<TAB><git -C><TAB><b> a git pull lands <b> (unless <b> is the current branch)
#   cur<TAB><git -C>          a push or gh pr of the current branch
#   all<TAB><git -C>          git push --all/--mirror: every local branch
#   co<TAB><git -C><TAB><b>   git checkout/switch <b> (a branch, a commit or a path)
#   nb<TAB><git -C><TAB><b>   git checkout -b/switch -c <b>, or a detached HEAD (no <b>)
# Prints nothing when the input isn't JSON with a tool_input.command string.
parse() {
  awk '
    { s = s (NR > 1 ? "\n" : "") $0 }
    END {
      n = split(s, sc, ""); i = 1; key = ""; bad = 0; have = 0; cwd = ""; tool = ""
      while (i <= n) {
        c = sc[i]
        if (c == "\"") {
          v = jstr()
          if (bad) exit
          j = i
          while (sc[j] ~ /[ \t\r\n]/) j++
          if (sc[j] == ":") { key = v; i = j + 1; continue }
          if (key == "command" && !have) { cmd = v; have = 1 }
          else if (key == "cwd" && cwd == "") cwd = v
          else if (key == "tool_name" && tool == "") tool = v
          key = ""
          continue
        }
        if (c == "{" || c == "}" || c == "[" || c == "]" || c == ",") key = ""
        i++
      }
      if (!have || (tool != "" && tool != "Bash")) exit
      if (cwd ~ /^\//) print "cd\t" cwd
      shell(cmd)
    }

    # A JSON string starting at s[i], decoded; leaves i after the closing quote. Plain
    # runs are copied whole, so a long string costs one pass.
    function jstr(   out, c, st) {
      out = ""; i++; st = i
      while (i <= n) {
        c = sc[i]
        if (c == "\"") { out = out substr(s, st, i - st); i++; return out }
        if (c == "\\") {
          out = out substr(s, st, i - st)
          i++; c = sc[i]
          if (c == "n") out = out "\n"
          else if (c == "t") out = out "\t"
          else if (c == "r" || c == "b" || c == "f") out = out " "
          else if (c == "u") { out = out uchar(substr(s, i + 1, 4)); i += 4 }
          else out = out c
          i++; st = i
          continue
        }
        i++
      }
      bad = 1
      return out
    }

    function uchar(h,   k, v, d) {
      v = 0
      for (k = 1; k <= 4; k++) {
        d = index("0123456789abcdef", tolower(substr(h, k, 1)))
        if (d == 0) return "?"
        v = v * 16 + d - 1
      }
      if (v == 10) return "\n"
      if (v >= 32 && v < 127) return sprintf("%c", v)
      return "?"
    }

    # Splits a shell command into segments of words, honouring quotes and escapes, and
    # analyses each segment. Separators: && || ; | & ( ) and newline. Redirections
    # (2>&1, >file) are dropped with their targets, and heredoc bodies are skipped.
    function shell(t,   m, k, c, e, d, st) {
      m = split(t, tc, ""); nw = 0; w = ""; inw = 0; skip = 0; nh = 0; hdw = 0
      for (k = 1; k <= m; k++) {
        c = tc[k]
        if (c == "'\''") {
          inw = 1; e = index(substr(t, k + 1), "'\''")
          if (e == 0) { w = w substr(t, k + 1); k = m } else { w = w substr(t, k + 1, e - 1); k += e }
          continue
        }
        if (c == "\"") {
          inw = 1; k++; st = k
          while (k <= m && tc[k] != "\"") {
            if (tc[k] == "\\" && k < m && index("\"\\$`", tc[k + 1])) { w = w substr(t, st, k - st); k++; st = k }
            k++
          }
          w = w substr(t, st, k - st)
          continue
        }
        if (c == "\\") { k++; if (k <= m && tc[k] != "\n") { w = w tc[k]; inw = 1 }; continue }
        if (c == " " || c == "\t") { endword(); continue }
        if (c == "#" && !inw) { while (k < m && tc[k + 1] != "\n") k++; continue }
        if (c == ">" || c == "<" || (c == "&" && tc[k + 1] == ">")) {
          if (w ~ /^[0-9]+$/) { w = ""; inw = 0 } else endword()
          if (c == "<" && tc[k + 1] == "<" && tc[k + 2] != "<") {
            k++; hstrip = (tc[k + 1] == "-"); if (hstrip) k++
            hdw = 1
          } else while (k < m && index("<>&|", tc[k + 1])) k++
          skip = 1
          continue
        }
        if (index(";&|()\n", c)) {
          endword(); endseg()
          if (c == "\n" && nh) k = bodies(t, k, m)
          continue
        }
        w = w c; inw = 1
      }
      endword(); endseg()
    }

    # Skips the bodies of the heredocs opened on the line ending at t[k]; returns the
    # index of the newline ending the last terminator line.
    function bodies(t, k, m,   h, st, e, line) {
      for (h = 1; h <= nh; h++) {
        while (k < m) {
          st = k + 1; e = st
          while (e <= m && tc[e] != "\n") e++
          line = substr(t, st, e - st)
          if (hs[h]) sub(/^\t+/, "", line)
          k = e
          if (line == hq[h]) break
        }
      }
      nh = 0
      return k
    }

    function endword() {
      if (inw) {
        if (skip) { skip = 0; if (hdw) { hq[++nh] = w; hs[nh] = hstrip; hdw = 0 } }
        else words[++nw] = w
      }
      w = ""; inw = 0
    }

    function endseg() {
      if (nw > 0) segment()
      nw = 0; skip = 0
    }

    function segment(   p, o, d, k, cdir, sub_, dd, del, nb, pos, nref, src, all, tg, nn, newb, det, npos) {
      p = 1
      while (p <= nw) {
        if (words[p] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) p++
        else if (words[p] == "env") {
          p++
          while (p <= nw && words[p] ~ /^-/) { if (words[p] ~ /^(-u|--unset|-C|--chdir)$/) p++; p++ }
        }
        else if (words[p] == "command" || words[p] == "time") { p++; while (p <= nw && words[p] ~ /^-[pvV]$/) p++ }
        else break
      }
      if (p > nw) return
      if (words[p] == "cd") {
        if (words[p + 1] == "--") p++
        if (p + 1 > nw) print "cd\t" ENVIRON["HOME"]
        else if (words[p + 1] != "-") print "cd\t" words[p + 1]
        return
      }
      if (words[p] == "gh" || words[p] ~ /\/gh$/) { gh(p + 1); return }
      if (words[p] != "git" && words[p] !~ /\/git$/) return
      p++; cdir = "."
      while (p <= nw && words[p] ~ /^-/) {
        o = words[p]
        if (o == "-C") { p++; d = words[p]; cdir = (d ~ /^\//) ? d : cdir "/" d }
        else if (o == "-c" || o == "--git-dir" || o == "--work-tree" || o == "--namespace" || o == "--config-env") p++
        p++
      }
      sub_ = words[p++]; dd = 0
      if (sub_ == "merge") {
        for (; p <= nw; p++) {
          o = words[p]
          if (!dd && o == "--") dd = 1
          else if (!dd && o == "-") ref(cdir, "@{-1}")
          else if (!dd && o ~ /^-/) { if (o ~ /^(-m|-s|-X|-F|--file|--strategy|--strategy-option|--into-name)$/) p++ }
          else ref(cdir, o)
        }
      } else if (sub_ == "pull") {
        pos = 0
        for (; p <= nw; p++) {
          o = words[p]
          if (!dd && o == "--") dd = 1
          else if (!dd && o ~ /^-/) { if (o ~ /^(-s|-X|--strategy|--strategy-option|--depth|--upload-pack|-o|--server-option|-j|--jobs)$/) p++ }
          else if (++pos > 1) {
            sub(/^\+/, "", o)
            src = (index(o, ":") ? substr(o, 1, index(o, ":") - 1) : o)
            if (src != "") print "into\t" cdir "\t" src
          }
        }
      } else if (sub_ == "checkout" || sub_ == "switch") {
        tg = ""; nn = ""; newb = 0; det = 0; npos = 0
        for (; p <= nw; p++) {
          o = words[p]
          if (!dd && o == "--") dd = 1
          else if (dd) npos += 2
          else if (o == "-") { npos++; if (tg == "") tg = "@{-1}" }
          else if (o ~ /^-/) {
            if (o ~ /^(-b|-B|-c|-C|--orphan|--create|--force-create)$/) { newb = 1; nn = words[++p] }
            else if (o == "--detach" || (sub_ == "switch" && o == "-d")) det = 1
          }
          else { npos++; if (tg == "") tg = o }
        }
        if (newb) print "nb\t" cdir "\t" nn
        else if (det) print "nb\t" cdir
        else if (npos == 1) print "co\t" cdir "\t" tg
      } else if (sub_ == "branch") {
        del = 0; nb = 0
        for (; p <= nw; p++) {
          o = words[p]
          if (!dd && o == "--") dd = 1
          else if (!dd && o ~ /^-/) {
            if (o == "--delete" || o ~ /^-[^-]*[dD]/) del = 1
            else if (o ~ /^(-u|--set-upstream-to|--contains|--no-contains|--merged|--no-merged|--points-at|--format|--sort)$/) p++
          }
          else names[++nb] = o
        }
        if (del) for (k = 1; k <= nb; k++) ref(cdir, names[k])
      } else if (sub_ == "push") {
        pos = 0; nref = 0; all = 0
        for (; p <= nw; p++) {
          o = words[p]
          if (!dd && o == "--") dd = 1
          else if (!dd && o ~ /^(--all|--mirror|--branches)$/) all = 1
          else if (!dd && o ~ /^--repo(=|$)/) { pos = 1; if (o == "--repo") p++ }
          else if (!dd && o ~ /^-/) { if (o ~ /^(-o|--push-option|--receive-pack|--exec)$/) p++ }
          else if (++pos > 1) {
            nref++
            sub(/^\+/, "", o)
            src = (index(o, ":") ? substr(o, 1, index(o, ":") - 1) : o)
            if (src == "refs/heads/*" && o ~ /:.*\*/) all = 1
            else if (src ~ /^(HEAD|@)([~^].*)?$/) print "cur\t" cdir "\t" src
            else if (src != "") ref(cdir, src)
          }
        }
        if (all) print "all\t" cdir
        else if (nref == 0) print "cur\t" cdir
      }
    }

    # gh pr create pushes the current branch (or --head); gh pr merge lands the PR of the
    # branch it names, or of the current branch when it names none. A PR number or URL
    # cannot be mapped to a branch offline, so it is taken as the current branch'\''s PR.
    function gh(p,   sub_, o, tg) {
      while (p <= nw && words[p] ~ /^-/) { if (words[p] ~ /^(-R|--repo)$/) p++; p++ }
      if (words[p] != "pr") return
      p++; sub_ = words[p++]; tg = ""
      if (sub_ == "create") {
        for (; p <= nw; p++) {
          o = words[p]
          if (o == "--head" || o == "-H") tg = words[++p]
          else if (o ~ /^--head=/) tg = substr(o, 8)
          else if (o ~ /^(-t|--title|-b|--body|-B|--base|-F|--body-file|-l|--label|-r|--reviewer|-a|--assignee|-m|--milestone|-p|--project|-R|--repo|-T|--template|--recover)$/) p++
        }
        sub(/^[^:]*:/, "", tg)
      } else if (sub_ == "merge") {
        for (; p <= nw; p++) {
          o = words[p]
          if (o ~ /^(-b|--body|-F|--body-file|-t|--subject|--match-head-commit|-A|--author-email|-R|--repo)$/) p++
          else if (o !~ /^-/ && tg == "") tg = o
        }
        if (tg ~ /^#?[0-9]+$/ || tg ~ /^https?:/) tg = ""
      } else return
      if (tg == "") print "cur\t."
      else ref(".", tg)
    }

    function ref(cdir, b) {
      if (b != "") print "ref\t" cdir "\t" b
    }
  '
}

main "$@" || true
exit 0
