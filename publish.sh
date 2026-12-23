#!/usr/bin/env bash
# Picks which FasterMP (SixM) build your friend's "VODKA Multiplayer" gets.
# His PC reads current.json from GitHub each time he starts multiplayer.
#
#   ./publish.sh status                 what current.json says now
#   ./publish.sh official               he follows the official FasterMP build (fastermp.app/download)
#   ./publish.sh custom [--label X] [--note "text"] [MODS_DIR]
#                                       upload the DLLs in MODS_DIR (default: vodka-mp's mods,
#                                       i.e. the build you play) as a release of this repo and
#                                       point him at it; SixM's own updater is switched off for him
#   ./publish.sh note "text"            a line shown to him at the next start ("" clears it)
#   ./publish.sh script                 publish an edited play-multiplayer.ps1 (bump $ScriptVersion
#                                       in it first); his copy replaces itself at the next start
#   ./publish.sh init                   first time only: create the public GitHub repo and push
#
# Needs gh (logged in) and python3. Every change is a commit to current.json, pushed to main;
# to roll back, publish the older build again (its release stays) or git revert.
set -euo pipefail

repo="Doodoocaca/friend-mp-setup"
here="$(cd "$(dirname "$0")" && pwd)"
manifest="$here/current.json"
default_mods="$HOME/Projects/vodka-mp/vodka/mods"

die() { echo "error: $*" >&2; exit 1; }

set_json() { # python expression run on manifest dict `m`
    python3 -I - "$manifest" "$@" <<'EOF'
import json, sys
path, expr, *args = sys.argv[1:]
with open(path) as f:
    m = json.load(f)
exec(expr, {"m": m, "args": args})
with open(path, "w") as f:
    json.dump(m, f, indent=2)
    f.write("\n")
EOF
}

push() {
    git -C "$here" add current.json play-multiplayer.ps1
    if git -C "$here" diff --cached --quiet; then
        echo "nothing changed"
        return
    fi
    git -C "$here" commit -q -m "$1"
    git -C "$here" push -q origin HEAD:main
    echo "pushed: $1"
}

script_version() {
    grep -m1 -oP '^\$ScriptVersion = \K[0-9]+' "$here/play-multiplayer.ps1"
}

cmd="${1:-status}"
shift || true
case "$cmd" in
status)
    cat "$manifest"
    ;;
official)
    set_json 'm["sixm"] = "official"'
    push "FasterMP: follow the official releases"
    ;;
custom)
    label="" note=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
        --label) label="$2"; shift 2 ;;
        --note) note="$2"; shift 2 ;;
        -*) die "unknown option $1" ;;
        *) break ;;
        esac
    done
    mods="${1:-$default_mods}"
    [[ -f "$mods/sixm.dll" ]] || die "no sixm.dll in $mods"
    files=("$mods/sixm.dll")
    [[ -f "$mods/sixm_host.dll" ]] && files+=("$mods/sixm_host.dll")
    sha="$(sha256sum "$mods/sixm.dll" | cut -c1-8)"
    [[ -n "$label" ]] || label="$(date -u +%Y%m%d-%H%M)-$sha"
    [[ "$label" =~ ^[A-Za-z0-9._-]+$ ]] || die "label may only use letters, digits, . _ -"
    tag="sixm-$label"
    if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
        echo "release $tag exists already, reusing it"
    else
        gh release create "$tag" -R "$repo" --title "FasterMP $label" \
            --notes "Custom FasterMP (SixM) build $label for VODKA Multiplayer." "${files[@]}"
    fi
    # Checksums of what is actually on GitHub, not of the local files.
    entries=()
    for f in "${files[@]}"; do
        name="$(basename "$f")"
        local_sha="$(sha256sum "$f" | cut -d' ' -f1)"
        remote="$(gh release view "$tag" -R "$repo" --json assets \
            --jq ".assets[] | select(.name == \"$name\") | .digest")"
        [[ "$remote" == "sha256:$local_sha" ]] || die "$name on GitHub ($remote) differs from $f"
        entries+=("$name" "https://github.com/$repo/releases/download/$tag/$name" "$local_sha")
    done
    set_json '
files = [{"name": args[i], "url": args[i + 1], "sha256": args[i + 2]} for i in range(1, len(args), 3)]
m["sixm"] = {"build": args[0], "files": files}' "$label" "${entries[@]}"
    [[ -n "$note" ]] && set_json 'm["note"] = args[0]' "$note"
    push "FasterMP: custom build $label"
    ;;
note)
    set_json 'm["note"] = args[0]' "${1:-}"
    push "Note: ${1:-(cleared)}"
    ;;
script)
    v="$(script_version)"
    [[ -n "$v" ]] || die "no \$ScriptVersion line in play-multiplayer.ps1"
    set_json 'm["script"] = int(args[0])' "$v"
    push "Start script version $v"
    ;;
init)
    if gh repo view "$repo" >/dev/null 2>&1; then
        die "$repo exists already"
    fi
    git -C "$here" rev-parse HEAD >/dev/null 2>&1 || die "commit the files first"
    gh repo create "$repo" --public --source "$here" --remote origin --push \
        --description "Personal setup scripts for playing with a friend (unofficial)"
    ;;
*)
    die "unknown command $cmd (status, official, custom, note, script, init)"
    ;;
esac
