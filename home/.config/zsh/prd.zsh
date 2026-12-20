# prd <pr>        fetch a PR head and base as refs pr/<n> and pr/<n>-base, print the diffstat
# prd <pr> -d     also show the diff in delta
prd() {
  local n=$1 meta head base
  [[ -z $n ]] && { echo "usage: prd <pr-number> [-d]"; return 1; }
  meta=$(gh pr view "$n" --json headRefName,baseRefName -q '.headRefName + " " + .baseRefName') || return 1
  head=${meta% *}; base=${meta#* }
  git fetch --quiet origin "+pull/${n}/head:refs/heads/pr/${n}" "+refs/heads/${base}:refs/heads/pr/${n}-base" || return 1
  echo "pr/$n ($head) vs pr/$n-base ($base)"
  git diff --stat "pr/$n-base...pr/$n" | tail -1
  echo "GitLens: Search & Compare > Compare References > pr/$n vs pr/$n-base > Open All Changes"
  if [[ $2 == -d ]]; then git diff "pr/${n}-base...pr/${n}" | delta --side-by-side; fi
}
# prd-clean       delete every local pr/* ref
prd-clean() { git for-each-ref --format='%(refname:short)' 'refs/heads/pr/' | xargs -n1 git branch -D; }
