#!/usr/bin/env bash
set -euo pipefail

APP_NAME="NoboruPlus"
TITLE_ID="NOBPL0001"
VPK_NAME="NoboruPlus.vpk"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if [[ "${BUILD_UPDATER:-1}" == "1" ]] && command -v arm-vita-eabi-gcc >/dev/null 2>&1; then
	echo "==> Building NoboruPlus Updater (NOBPLUPDT)..."
	make -C updater clean >/dev/null 2>&1 || true
	make -C updater
	mkdir -p source/updater
	cp -f updater/eboot.bin source/updater/eboot.bin
	cp -f updater/param.sfo source/updater/param.sfo
fi

if command -v vita-mksfoex >/dev/null 2>&1; then
	echo "==> Generating param.sfo (${TITLE_ID} - ${APP_NAME})..."
	vita-mksfoex -s TITLE_ID="${TITLE_ID}" "${APP_NAME}" source/sce_sys/param.sfo
else
	echo "WARNING: vita-mksfoex not found; reusing existing source/sce_sys/param.sfo"
fi

rm -f "${VPK_NAME}"
echo "==> Packaging ${VPK_NAME}..."
if command -v 7z >/dev/null 2>&1; then
	(cd source && 7z a -tzip "../${VPK_NAME}" -r ./* >/dev/null)
elif command -v zip >/dev/null 2>&1; then
	(cd source && zip -rq "../${VPK_NAME}" .)
elif command -v python3 >/dev/null 2>&1; then
	python3 -c '
import os, zipfile
vpk = "'"${VPK_NAME}"'"
root = "source"
with zipfile.ZipFile(vpk, "w", zipfile.ZIP_DEFLATED) as zf:
    for dirpath, _, filenames in os.walk(root):
        for fn in sorted(filenames):
            full = os.path.join(dirpath, fn)
            arc = os.path.relpath(full, root)
            zf.write(full, arc)
'
else
	echo "ERROR: Need 7z, zip, or python3 to package ${VPK_NAME}" >&2
	exit 1
fi

echo "==> Done: ${VPK_NAME} ($(du -h "${VPK_NAME}" | cut -f1))"
