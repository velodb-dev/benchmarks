#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/../engines/doris_engine.sh"
calls=$(mktemp)
trap 'rm -f "$calls"' EXIT

curl() {
    local method
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -X) method=$2; shift ;;
            -w) [[ "$2" == '\n%{http_code}' ]] || return 2; shift ;;
            http://*) [[ "$1" == 'http://be:8040/api/file_cache?op=clear&sync=true' ]] || return 2 ;;
        esac
        shift
    done
    echo "$method" >> "$calls"
    if [[ "$method" == GET ]]; then
        [[ "$get_status" != timeout ]] || return 28
        printf 'body\n%s' "$get_status"
    else
        printf 'body\n%s' "$post_status"
    fi
}

check() {
    local get_status=$1 post_status=$2 expected=$3 methods=$4 output rc=0
    : > "$calls"
    output=$(clear_doris_file_cache_on_be be 2>&1) || rc=$?
    [[ "$rc" == "$expected" && "$(paste -sd, "$calls")" == "$methods" ]] || {
        echo "Unexpected result for GET $1 POST $2: $output" >&2
        exit 1
    }
    if [[ $rc == 0 ]]; then [[ "$output" == *$'\nbody' ]]; fi
}
check 200 500 0 GET
check 404 200 0 GET,POST
check 405 200 0 GET,POST
check 404 404 1 GET,POST
check 405 500 1 GET,POST
for status in 401 403 500 timeout; do check "$status" 200 1 GET; done
echo "9 file cache checks passed"
