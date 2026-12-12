#!/bin/sh
# Run the inert-in-compiz case and its control with the freshly built library
# preloaded. The loader is copied (not linked: /proc/self/exe follows links)
# to a file named compiz and to one named not-compiz. Called under xvfb-run.
# usage: run-inert.sh <library> <loader binary> <plugin.so>

set -u

library=$1
loader=$2
plugin=$3

runtime=$(mktemp -d)
trap 'rm -rf -- "${runtime:?}"' EXIT
chmod 700 "$runtime"

unset XDG_CURRENT_DESKTOP GTK_CSD GTK_THEME DESKTOP_SESSION
export GDK_BACKEND=x11 GTK_A11Y=none NO_AT_BRIDGE=1 \
	GSETTINGS_BACKEND=memory DBUS_SESSION_BUS_ADDRESS=disabled: \
	HOME="$runtime" XDG_RUNTIME_DIR="$runtime" \
	XDG_CONFIG_HOME="$runtime/config" XDG_CACHE_HOME="$runtime/cache"

cp "$loader" "$runtime/compiz"
cp "$loader" "$runtime/not-compiz"

failed=""
for name in compiz not-compiz; do
	echo "=== inert-$name"
	LD_PRELOAD="$library" timeout -k 5 60 "$runtime/$name" "$plugin" \
		2> "$runtime/$name.err"
	rc=$?
	cat "$runtime/$name.err"
	if [ "$name" = compiz ] && ! grep -q "GTK-NoCSD: inactive in compiz" "$runtime/$name.err"; then
		echo "  FAIL: no \"inactive in compiz\" line on stderr"
		rc=1
	fi
	if [ "$name" = not-compiz ] && grep -q "GTK-NoCSD: inactive in compiz" "$runtime/$name.err"; then
		echo "  FAIL: the control printed \"inactive in compiz\""
		rc=1
	fi
	if [ "$rc" -eq 0 ]; then
		echo "=== inert-$name: PASS"
	else
		echo "=== inert-$name: FAIL (exit $rc)"
		failed="$failed $name"
	fi
done

[ -z "$failed" ] || { echo "inert cases failed:$failed"; exit 1; }
