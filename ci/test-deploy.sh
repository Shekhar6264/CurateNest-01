#!/bin/bash
# Exercise the real deployment script against disposable state and fake services.
set -euo pipefail
export HOME="$(mktemp -d)"
trap 'rm -rf "$HOME"' EXIT
export sha=1234567890123456789012345678901234567890
mkdir "$HOME/CurateNest-01"
touch "$HOME/CurateNest-01/compose.yaml"
git() { echo "$sha"; }
flock() { :; }
sleep() { :; }
df() { printf 'disk\nroot 5000 2000 3000\n'; }
awk() {
    if [[ ${2:-} == /proc/meminfo ]]; then echo 300; else command awk "$@"; fi
}
curl() {
    case "${!#}" in
        */revision.txt) echo "${revision:-$sha}" ;;
        */health) echo '"online"' ;;
        *) echo 'id="root"' ;;
    esac
}
docker() {
    case "$*" in
        'inspect '*mongo-1) echo healthy ;;
        'inspect '*caddy) echo true ;;
        'manifest '*) [[ ${ready:-yes} == yes ]] ;;
        'image inspect '*Labels*) echo "$sha" ;;
        'image inspect '*) echo "shekhar6264/curatenest@sha256:$sha" ;;
        'compose '*" up "*) echo "$*" >> "$HOME/changes" ;;
        *) echo ok ;;
    esac
}
export -f git flock sleep df awk curl docker
run() { bash ci/deploy.sh "$@"; }
run CHECK
ready=no run SYNC
test ! -e "$HOME/changes"
run SYNC
run SYNC
test "$(wc -l < "$HOME/changes")" -eq 1
sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
if revision=wrong run SYNC; then exit 1; fi
test "$(wc -l < "$HOME/changes")" -eq 3
grep -q curatenest-backup "$HOME/CurateNest-01/compose.override.yaml"
run SYNC
test "$(wc -l < "$HOME/changes")" -eq 3
echo 'Deployment simulations passed'
