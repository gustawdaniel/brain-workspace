#!/usr/bin/env bash
# sync.sh — klonuje albo aktualizuje wszystkie repozytoria Brain OS obok tego pliku.
# Nie dotyka repo z niezacommitowanymi zmianami ani gałęzi innej niż main
# (tam jest Twoja praca nad PR) — tylko o nich informuje.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

failed=0
while read -r dir repo _; do
  [[ -z "$dir" || "$dir" == \#* ]] && continue
  if [[ ! -d "$dir/.git" ]]; then
    echo "📥 $dir ← $repo"
    git clone --quiet "https://github.com/$repo.git" "$dir" || { echo "❌ $dir: clone nie powiódł się" >&2; failed=1; }
    continue
  fi
  branch=$(git -C "$dir" branch --show-current)
  if [[ -n "$(git -C "$dir" status --porcelain)" ]]; then
    echo "⏭️  $dir: niezacommitowane zmiany — pomijam"
    continue
  fi
  remote=origin
  git -C "$dir" remote | grep -qx upstream && remote=upstream
  git -C "$dir" fetch --quiet "$remote" || { echo "❌ $dir: fetch $remote nie powiódł się" >&2; failed=1; continue; }
  if [[ "$branch" != "main" ]]; then
    echo "⏭️  $dir: jesteś na gałęzi $branch — pobrałem $remote, nie przełączam"
    continue
  fi
  if git -C "$dir" merge --ff-only --quiet "$remote/main" 2>/dev/null; then
    echo "✅ $dir ($(git -C "$dir" log -1 --format=%cs) $(git -C "$dir" log -1 --format=%s | cut -c1-60))"
  else
    echo "❌ $dir: main rozjechał się z $remote/main — sprawdź ręcznie (git -C $dir log --oneline main...$remote/main)" >&2
    failed=1
  fi
done < repos.txt
exit $failed
