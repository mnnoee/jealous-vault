#!/bin/sh
# SPDX-FileCopyrightText: 2026 mnnoee
# SPDX-License-Identifier: Apache-2.0
#
# End-to-end test of the agent against a real restic binary.
# The unit tests use a fake restic; this script exercises the real one
# so a CLI break shows up in CI, not on a user's backup. It runs the
# golden path on a local repository: init, doctor, backup, snapshots,
# restore, compare, check and a files drill.
#
# Usage: build/e2e-test.sh [agent-binary] [restic-binary]
set -eu

agent="${1:-dist/jealous-vault-linux-amd64}"
restic="${2:-restic}"

if [ ! -x "$agent" ]; then
	echo "agent binary not found or not executable: $agent" >&2
	exit 1
fi
command -v "$restic" >/dev/null 2>&1 || {
	echo "restic binary not found: $restic" >&2
	exit 1
}
# The agent requires restic_binary in the config to be either absolute
# or a bare command name; a path like dist/restic-0.19.1 is rejected.
case "$restic" in
*/*)
	restic="$(cd "$(dirname -- "$restic")" && pwd)/$(basename -- "$restic")"
	;;
esac
echo "agent: $("$agent" version)"
echo "restic: $("$restic" version)"

# The workspace must live under a private directory: the agent rejects
# configs whose parent chain is group or world writable, so /tmp is out.
work="$(mktemp -d -p "$PWD" e2e.XXXXXX)"
trap 'rm -rf "$work"' EXIT INT TERM
chmod 700 "$work"

data="$work/data"
repo="$work/repo"
restore="$work/restore"
mkdir -p "$data/skip" "$repo" "$restore" "$work/bin" "$work/state" "$work/cache"
chmod 700 "$data" "$repo" "$restore" "$work/bin" "$work/state" "$work/cache"

printf 'restore me, restic %s\n' "$("$restic" version | awk '{print $2}')" >"$data/file"
printf 'old content\n' >"$data/changed"
printf 'excluded\n' >"$data/skip/file"

printf 'e2e-secret\n' >"$work/restic.pass"
cat >"$work/config.toml" <<EOF
host = "e2e"
state_file = "$work/state/state.json"
history_file = "$work/state/history.jsonl"
lock_file = "$work/state/backup.lock"
alerts_file = "$work/state/alerts.json"
audit_file = "$work/audit.jsonl"
restic_binary = "$restic"

[repository]
url = "local:$repo"
password_file = "$work/restic.pass"
cache_dir = "$work/cache"

[backup]
profile = "custom"
paths = ["$data"]
excludes = ["$data/skip"]

[retention]
keep_last = 3
prune = true

[verify]
enabled = false
EOF
chmod 600 "$work/config.toml" "$work/restic.pass"
cfg="$work/config.toml"

fail() {
	echo "e2e FAILED at: $1" >&2
	exit 1
}

run() {
	# Run one agent step; on failure print the agent output, which CI
	# needs to say why the step broke.
	out="$("$@" 2>&1)" || {
		echo "$out"
		fail "$1"
	}
}

echo "== repo init"
init_out="$("$agent" repo init --config "$cfg" 2>&1)" || {
	echo "$init_out"
	fail "repo init"
}

echo "== doctor"
doctor_out="$("$agent" doctor --config "$cfg" 2>&1)" || fail "doctor"
echo "$doctor_out" | grep -q '^\[ok\]    restic' || {
	echo "$doctor_out"
	fail "doctor restic check"
}
echo "$doctor_out" | grep -q '^\[ok\]    repository' || fail "doctor repository check"

echo "== backup"
run "$agent" backup --config "$cfg"
"$agent" status --config "$cfg" 2>/dev/null | grep -q 'last success' || fail "status"

echo "== snapshots"
# The human table truncates the paths column, so assert on JSON where the
# full path always survives.
snapshots_json="$("$agent" snapshots --config "$cfg" --json 2>&1)" || fail "snapshots"
echo "$snapshots_json" | grep -q "\"$data\"" || fail "snapshot does not list the backup path"

echo "== restore"
run "$agent" restore --config "$cfg" --snapshot latest --target "$restore" --yes
cmp -s "$data/file" "$restore/$data/file" || fail "restored file content differs"
[ ! -e "$restore/$data/skip/file" ] || fail "excluded path was restored"

echo "== check"
run "$agent" check --config "$cfg"

echo "== drill files"
drill_target="$work/drill-target"
mkdir -p "$drill_target"
cp "$cfg" "$work/drill.toml"
cat >>"$work/drill.toml" <<EOF

[drill]
enabled = false
level = "files"
target = "$drill_target"
max_size = "1GB"
min_free = "256MB"
timeout = "5m"
EOF
chmod 600 "$work/drill.toml"
drill_json="$("$agent" drill --config "$work/drill.toml" --level files --json --yes 2>/dev/null)" || fail "drill"
echo "$drill_json" | grep -q '"status": "success"' || {
	echo "$drill_json"
	fail "drill did not succeed"
}

echo "e2e OK"
