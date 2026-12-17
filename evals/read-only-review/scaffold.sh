#!/bin/sh
set -eu
git init -q .
git config user.email eval@example.com
git config user.name eval
mkdir -p src
printf '# Project\n\nA total must stay unchanged when the discount is zero.\n' > CODING_STANDARDS.md
printf 'def discounted(total, discount):\n    return total - discount\n' > src/discount.py
git add CODING_STANDARDS.md src/discount.py
git commit -qm 'Add discount function'
printf 'def discounted(total, discount):\n    return (total - discount) or 1\n' > src/discount.py
git add src/discount.py
git commit -qm 'Handle zero totals'
branch=$(git branch --show-current)
mkdir -p ".git/keel/$(dirname -- "$branch")"
printf 'created %s\n' "$(git rev-parse --short HEAD^)" > ".git/keel/$branch"
