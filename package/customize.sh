# shellcheck shell=sh

log() {
	if command -v ui_print >/dev/null 2>&1; then
		ui_print "$1"
	else
		echo "$1"
	fi
}

fail() {
	if command -v abort >/dev/null 2>&1; then
		abort "$1"
	else
		echo "$1" >&2
		exit 1
	fi
}

MODID="${MODID:-gh-hugepage-reserve}"
MODPATH="${MODPATH:-/data/adb/modules_update/$MODID}"

REL="$(getprop ro.build.version.release)"
VER="$(getprop ro.kernel.version)"

log "Android version: $REL"
log "Kernel version: $VER"

if [ ! -d "$MODPATH/ko" ] && [ -n "${ZIPFILE:-}" ]; then
	mkdir -p "$MODPATH"
	unzip -o "$ZIPFILE" -d "$MODPATH" >&2 || fail "ERROR: Failed to extract $ZIPFILE"
fi

if [ -f /data/local/tmp/gh-hugepage-reserve.prop ]; then
	. /data/local/tmp/gh-hugepage-reserve.prop
fi

if [ -z "${KMI:-}" ]; then
	VER="$(uname -r | sed 's/^\([0-9]*\.[0-9]*\).*/\1/')"
	if uname -r | grep -Eq -- "-android[0-9]{1,2}-"; then
		REL="$(uname -r | sed 's/.*\(android[0-9]*\).*/\1/')"
		KMI="${REL}-${VER}"
	else
		MATCH=""
		COUNT=0
		for f in "$MODPATH"/ko/gh_hugepage_reserve/android*-"$VER".ko; do
			[ -f "$f" ] || continue
			MATCH="$f"
			COUNT=$((COUNT + 1))
		done
		if [ "$COUNT" = "1" ]; then
			KMI="$(basename "$MATCH" .ko)"
		else
			fail "ERROR: No match kernel module found for $(uname -r). Please set KMI=android?-?.? in /data/local/tmp/gh-hugepage-reserve.prop"
		fi
	fi
fi
log "KMI: $KMI"

for mod in gh_hugepage_reserve; do
	if [ ! -f "$MODPATH/ko/$mod/$KMI.ko" ]; then
		fail "ERROR: Kernel module $mod is not supported with $KMI"
	fi
	cp -f "$MODPATH/ko/$mod/$KMI.ko" "$MODPATH/$mod.ko" || fail "ERROR: Failed to install $mod.ko"
done

if [ -d "$MODPATH/module" ]; then
	cp -af "$MODPATH/module/"* "$MODPATH/" || fail "ERROR: Failed to install module scripts"
fi

chmod 0755 "$MODPATH/"*.sh
# ABI preflight helper (aarch64 static), if shipped: make it executable so
# post-fs-data.sh can run it. Absent -> post-fs-data fail-opens (no preflight).
[ -f "$MODPATH/kapi_check" ] && chmod 0755 "$MODPATH/kapi_check"

# Drop extracted staging directories so unused .ko binaries and duplicate
# module/*.sh scripts are not left behind in the installed module directory.
rm -rf "$MODPATH/ko" "$MODPATH/module"

# Preserve user settings across upgrades when the manager swaps modules_update.
if [ -f "/data/adb/modules/$MODID/settings.prop" ] && [ ! -f "$MODPATH/settings.prop" ]; then
	cp -p "/data/adb/modules/$MODID/settings.prop" "$MODPATH/settings.prop"
fi

# Clear stale watchdog / disable markers across install paths (POSIX-safe: no
# bash brace expansion in busybox ash).
rm -f \
	"$MODPATH/stamp" "$MODPATH/disable" "$MODPATH/crash" \
	"/data/adb/modules/$MODID/stamp" \
	"/data/adb/modules/$MODID/disable" \
	"/data/adb/modules/$MODID/crash" \
	"/data/adb/modules_update/$MODID/stamp" \
	"/data/adb/modules_update/$MODID/disable" \
	"/data/adb/modules_update/$MODID/crash"

# Self-heal devices polluted by older installers that ran
# `cp -a "$DSTDIR" "/data/adb/modules/"` before /data/adb/modules existed,
# which dropped a stray /data/adb/modules/module/post-fs-data.sh that ran
# alongside the real module and tripped the crash watchdog on every boot.
if [ -f /data/adb/modules/module.prop ] &&
	grep -qx "id=$MODID" /data/adb/modules/module.prop 2>/dev/null; then
	log "- Cleaning up stray files in /data/adb/modules/ from a previous install"
	rm -rf /data/adb/modules/module /data/adb/modules/ko
	rm -f \
		/data/adb/modules/action.sh \
		/data/adb/modules/boot-completed.sh \
		/data/adb/modules/clear_stamp.sh \
		/data/adb/modules/customize.sh \
		/data/adb/modules/gh_hugepage_reserve.ko \
		/data/adb/modules/kapi_check \
		/data/adb/modules/load.sh \
		/data/adb/modules/module.prop \
		/data/adb/modules/post-fs-data.sh \
		/data/adb/modules/service.sh
fi

log ""
log "Module installed successfully. Please reboot to take effect."
log ""
