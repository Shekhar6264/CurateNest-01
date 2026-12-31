#!/bin/bash
set -euo pipefail
action=${1:-SYNC}
case "$action" in SYNC|CHECK|ROLLBACK) ;; *) exit 2 ;; esac
umask 077
cd "$HOME/CurateNest-01"
exec 9<compose.yaml
flock -n 9 || { echo "Another deployment holds the lock"; exit 1; }
project=curatenest-3000
repo=shekhar6264/curatenest
active=compose.override.yaml
state="$HOME/.curatenest-releases"
head_sha() {
    git ls-remote --exit-code https://github.com/Shekhar6264/CurateNest-01.git refs/heads/main | cut -f1
}
release=$(head_sha)
[[ "$release" =~ ^[0-9a-f]{40}$ ]]
if [[ "$action" == SYNC && -f "$state/handled" && "$(cat "$state/handled")" == "$release" ]]; then
    exit 0
fi
mark_handled() {
    echo "$release" > "$state/handled.tmp"
    mv "$state/handled.tmp" "$state/handled"
}
marker='# Managed by CurateNest production pipeline'
for file in compose.override.yml docker-compose.override.yml docker-compose.override.yaml; do
    if [ -e "$file" ]; then echo "Review existing override $file"; exit 1; fi
done
if [ -e "$active" ] && [ "$(head -1 "$active")" != "$marker" ]; then
    echo "Refusing to overwrite an existing custom override"; exit 1
fi
base() { docker compose -p "$project" -f compose.yaml "$@"; }
apply_pair() {
    docker compose -p "$project" -f compose.yaml -f "$1" up -d --no-deps --no-build --pull never --force-recreate --wait --wait-timeout 120 server client
}
probe() {
    curl -fsS --max-time 6 http://127.0.0.1:3000/api/health | grep -q '"online"' &&
    curl -fsS --max-time 6 --resolve nexthire.live:443:127.0.0.1 https://nexthire.live/ | grep -q 'id="root"' &&
    curl -fsS --max-time 6 --resolve nexthire.live:443:127.0.0.1 https://nexthire.live/api/health | grep -q '"online"'
}
verify() {
    for i in {1..8}; do
        if probe && { [[ -z "${1:-}" ]] || [[ "$(curl -fsS --max-time 6 --resolve nexthire.live:443:127.0.0.1 https://nexthire.live/revision.txt)" == "$1" ]]; }; then
            echo 'Frontend and API healthy via Caddy'
            return 0
        fi
        sleep 3
    done
    return 1
}
base config -q
base ps
test "$(docker inspect -f '{{.State.Health.Status}}' curatenest-3000-mongo-1)" = healthy
test "$(docker inspect -f '{{.State.Running}}' caddy)" = true
disk=$(df -Pm / | awk 'NR==2 {print $4}')
ram=$(awk '/^MemAvailable:/ {print int($2/1024)}' /proc/meminfo)
echo "Available: $disk MiB disk, $ram MiB RAM"
for service in client server; do
    docker inspect -f '{{.Name}} {{.Config.Image}} {{.Image}}' "$project-$service-1"
done
if [[ "$action" == ROLLBACK ]]; then
    test -s "$state/previous.yaml" || { echo 'No saved rollback pair'; exit 1; }
    cat "$state/previous.yaml"
    mark_handled
    apply_pair "$state/previous.yaml"
    verify
    cp "$state/previous.yaml" "$active.tmp"
    mv "$active.tmp" "$active"
    exit 0
fi
probe || { echo 'Existing site failed preflight'; exit 1; }
if [ "$action" = CHECK ]; then echo "Read-only check complete for $release"; exit 0; fi
for service in client server; do
    image="$repo:gha-$service-$release"
    if ! docker manifest inspect "$image" >/dev/null; then
        echo "Waiting for $image"
        exit 0
    fi
    echo "Verified $image"
done
# Conservative lab margins, not estimates of actual image or application size.
for attempt in {1..7}; do
    disk=$(df -Pm / | awk 'NR==2 {print $4}')
    ram=$(awk '/^MemAvailable:/ {print int($2/1024)}' /proc/meminfo)
    if [ "$disk" -ge 1200 ] && [ "$ram" -ge 200 ]; then break; fi
    echo "Insufficient headroom: $disk MiB disk, $ram MiB RAM"
    if [ "$attempt" -eq 7 ]; then exit 1; fi
    sleep 15
done
mkdir -p "$state"
stamp=$(date -u +%Y%m%d%H%M%S)
old="$state/$stamp.yaml"
next="$state/$stamp-next.yaml"
echo "$marker" > "$old"
echo services: >> "$old"
cp "$old" "$next"
for service in client server; do
    image="$repo:gha-$service-$release"
    docker pull "$image"
    test "$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image")" = "$release"
    digest=$(docker image inspect -f '{{range .RepoDigests}}{{println .}}{{end}}' "$image" | grep "^$repo@sha256:" | head -1)
    test -n "$digest"
    echo "  $service: {image: '$digest'}" >> "$next"
done
[[ "$(head_sha)" == "$release" ]] || exit 0
for service in client server; do
    id=$(docker inspect -f '{{.Image}}' "$project-$service-1")
    backup="curatenest-backup-$service:$stamp"
    docker tag "$id" "$backup"
    echo "  $service: {image: '$backup'}" >> "$old"
done
docker compose -p "$project" -f compose.yaml -f "$next" config -q
test "$(df -Pm / | awk 'NR==2 {print $4}')" -ge 600 || { echo 'Low disk after pull'; exit 1; }
cp "$old" "$state/previous.yaml"
restore() {
    trap - EXIT INT TERM HUP
    mark_handled || echo 'Failed to record failed revision'
    echo "Deployment failed. Restoring saved images from $old"
    if apply_pair "$old" && verify; then
        cp "$old" "$active.tmp" && mv "$active.tmp" "$active"
        echo 'Previous images restored'
    else
        echo "URGENT: recovery failed. Inspect docker compose ps and logs on EC2."
    fi
    exit 1
}
trap restore EXIT
trap 'exit 1' INT TERM HUP
apply_pair "$next"
verify "$release"
cp "$next" "$active.tmp"
mv "$active.tmp" "$active"
mark_handled
trap - EXIT INT TERM HUP
echo "Released $release. Previous image pair saved at $old"
