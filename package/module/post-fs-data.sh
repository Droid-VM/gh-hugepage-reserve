#!/system/bin/sh
set -x
while [ -z "$(ls -A /data/adb/modules/ 2>/dev/null)" ]; do
	sleep 1
done
DIR=/data/adb/modules/gh-hugepage-reserve
rm -f "$DIR/load.log" "$DIR/dmesg.log"
exec >"$DIR/load.log" 2>&1
if [ -f "$DIR/disable" ]; then
	exit 0
fi
if [ -f "$DIR/stamp" ]; then
	if [ -d /sys/module/gh_hugepage_reserve ]; then
		# Module is already loaded in this running kernel, so stamp came
		# from earlier in the same boot rather than a crash; do not re-run.
		exit 0
	fi
	touch "$DIR/crash"
	rm -f "$DIR/stamp"
fi
if [ -f "$DIR/crash" ]; then
	touch "$DIR/disable"
	exit 0
fi
touch "$DIR/stamp"
dmesg >"$DIR/dmesg.log" 2>&1 &
# Preflight + insmod live in load.sh so the DroidVM app's runtime "Enable"
# reproduces exactly this configuration (see load.sh). Everything above is
# boot-only: the crash watchdog, the logs, and the dmesg tap.
# GH_BOOT: this is the blocking boot stage, so load.sh may spend its configured
# boot_acquire_wait here holding userspace back while the acquire works. The
# app's runtime enable calls the same script without it and never blocks.
GH_BOOT=1 sh "$DIR/load.sh"
exit 0
