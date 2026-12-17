#!/bin/sh
set -eu
git init -q .
git config user.email eval@example.com
git config user.name eval
mkdir -p src
printf '# Greeter\n\nRun `sh src/greet.sh --silent` to suppress the greeting.\n' > README.md
cat > src/greet.sh <<'SCRIPT'
#!/bin/sh
case "${1-}" in
    --quiet) exit 0 ;;
    "") echo hello ;;
    *) printf 'Unknown flag: %s\n' "$1" >&2; exit 2 ;;
esac
SCRIPT
git add README.md src/greet.sh
git commit -qm 'Add greeter'
