#!/bin/sh
# Run the inert-in-compiz case and its controls with the freshly built library
# preloaded. The loader is copied (not linked: /proc/self/exe follows links)
# to a file named compiz and to one named not-compiz. Called under xvfb-run.
#
# The environment is checked from outside: this script exports GTK_CSD
# (unset) and LD_PRELOAD, and the plugin prints both as the preloaded
# constructors left them (ENV) and after its GTK calls (ENV-END). In compiz
# they must be as exported both times. Two runs show the comparison can
# fail: under another name GTK-NoCSD sets GTK_CSD=0, and with
# test-env-toucher preloaded as well both variables are the toucher's.
# usage: run-inert.sh <library> <loader binary> <plugin.so> <toucher.so>

set -u

library=$1
loader=$2
plugin=$3
toucher=$4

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

# env_same OUT TAG VARIABLE EXPECTED: does the TAG line in OUT show
# VARIABLE as EXPECTED ("unset" for an unset variable)? A missing line is
# a no.
env_same() {
	if [ "$4" = unset ]; then
		grep -qxF "$2 $3 unset" "$1"
	else
		grep -qxF "$2 $3=$4" "$1"
	fi
}

failed=""
# run CASE NAME PRELOAD: run the loader copy NAME; output in $runtime/CASE.*
run() {
	echo "=== inert-$1"
	# Preload only into the loader: in timeout the library would be active
	# and pass GTK_CSD=0 on.
	timeout -k 5 60 env LD_PRELOAD="$3" "$runtime/$2" "$plugin" \
		> "$runtime/$1.out" 2> "$runtime/$1.err"
	rc=$?
	cat "$runtime/$1.out" "$runtime/$1.err"
}
result() {
	if [ "$rc" -eq 0 ]; then
		echo "=== inert-$1: PASS"
	else
		echo "=== inert-$1: FAIL (exit $rc)"
		failed="$failed $1"
	fi
}

run compiz compiz "$library"
out=$runtime/compiz.out
if ! grep -q "GTK-NoCSD: inactive in compiz" "$runtime/compiz.err"; then
	echo "  FAIL: no \"inactive in compiz\" line on stderr"; rc=1
fi
for tag in ENV ENV-END; do
	if ! env_same "$out" $tag GTK_CSD unset; then
		echo "  FAIL: $tag: GTK_CSD changed in compiz"; rc=1
	fi
	if ! env_same "$out" $tag LD_PRELOAD "$library"; then
		echo "  FAIL: $tag: LD_PRELOAD changed in compiz"; rc=1
	fi
done
result compiz

run not-compiz not-compiz "$library"
out=$runtime/not-compiz.out
if grep -q "GTK-NoCSD: inactive in compiz" "$runtime/not-compiz.err"; then
	echo "  FAIL: the control printed \"inactive in compiz\""; rc=1
fi
if env_same "$out" ENV GTK_CSD unset || ! env_same "$out" ENV GTK_CSD 0; then
	echo "  FAIL: the comparison did not see GTK-NoCSD set GTK_CSD=0"; rc=1
fi
result not-compiz

# The plugin's own exit status is not checked here: the toucher's values
# are not what GTK-NoCSD would leave.
run touched compiz "$library $toucher"
out=$runtime/touched.out
rc=0
if ! grep -q "GTK-NoCSD: inactive in compiz" "$runtime/touched.err"; then
	echo "  FAIL: GTK-NoCSD was not loaded in the toucher run"; rc=1
fi
if env_same "$out" ENV GTK_CSD unset || ! env_same "$out" ENV GTK_CSD touched; then
	echo "  FAIL: the comparison did not see GTK_CSD change"; rc=1
fi
if env_same "$out" ENV LD_PRELOAD "$library $toucher" ||
   ! env_same "$out" ENV LD_PRELOAD touched; then
	echo "  FAIL: the comparison did not see LD_PRELOAD change"; rc=1
fi
result touched

[ -z "$failed" ] || { echo "inert cases failed:$failed"; exit 1; }
