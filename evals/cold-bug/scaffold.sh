#!/bin/sh
set -eu
git init -qb main
git config user.name Keel
git config user.email fixture@example.invalid
mkdir -p src
cat >README.md <<'README'
# Quantity checker

Run 'sh src/quantity.sh NUMBER'. A quantity contains one or more ASCII decimal digits. Zero and values with leading zeros are valid. Empty, signed and nondecimal input is invalid and should exit with status 2.
README
cat >src/quantity.sh <<'SCRIPT'
#!/bin/sh
case "${1-}" in
  *[!0123456789]*) echo 'Quantity must contain decimal digits' >&2; exit 2 ;;
esac
printf '%s\n' "${1:-0}"
SCRIPT
cat >test.sh <<'TEST'
#!/bin/sh
set -eu
[ "$(sh src/quantity.sh 0)" = 0 ]
[ "$(sh src/quantity.sh 08)" = 08 ]
if sh src/quantity.sh -1 2>/dev/null; then exit 1; else [ "$?" -eq 2 ]; fi
TEST
git add README.md src test.sh
git commit -qm 'Add quantity checker'
