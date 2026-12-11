#!/usr/bin/env bash
# Crisp Jailbreak for Linux: turns a server installed with srcds-arm into a jailbreak server:
# SM_Hosties v2 (last requests, rebel tracking), our plugins, jailbreak server settings and a map cycle.
#   sudo ./install.sh NAME [--stats-repo OWNER/NAME]
# Also runs the Discord report relay and the website stats export as services
# (crisp-reports@NAME, crisp-stats@NAME). Their secrets go in /etc/crisp-jailbreak/:
# discord-webhook.txt, and github-token.txt for --stats-repo.
# Needs SourceMod: run srcds-arm's install.sh with --sourcemod (or scripts/sourcemod.sh NAME) first.
# srcds-arm is expected in /opt/srcds-arm (its install location); set SRCDS_ARM_DIR to change that.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRCDS_ARM_DIR="${SRCDS_ARM_DIR:-/opt/srcds-arm}"
[ -f "$SRCDS_ARM_DIR/scripts/common.sh" ] || { echo "srcds-arm not found in $SRCDS_ARM_DIR (set SRCDS_ARM_DIR)" >&2; exit 1; }
# shellcheck source=/dev/null
. "$SRCDS_ARM_DIR/scripts/common.sh"

HOSTIES_VERSION="2.2.0"
HOSTIES_URL="https://github.com/dataviruset/sm-hosties/releases/download/v${HOSTIES_VERSION}/sm-hosties-${HOSTIES_VERSION}.zip"
HOSTIES_SHA256=""

require_root
[ $# -ge 1 ] || die "usage: sudo ./install.sh NAME [--stats-repo OWNER/NAME]"
INSTANCE="$1"; shift
STATS_REPO=""
while [ $# -gt 0 ]; do
  case "$1" in
    --stats-repo) STATS_REPO="${2:-}"; shift 2;;
    *) die "unknown option: $1";;
  esac
done
case "$STATS_REPO" in ''|[A-Za-z0-9_.-]*/[A-Za-z0-9_.-]*) ;; *) die "--stats-repo must look like owner/name";; esac
load_instance "$INSTANCE"
DEST="$GAMEDIR/cstrike"
[ -d "$DEST/addons/sourcemod" ] || die "SourceMod is not installed in $NAME. Run: sudo ${OPT_DIR}/scripts/sourcemod.sh $NAME"
need_cmd unzip

# 1. SM_Hosties
fetch "$HOSTIES_URL" "${DOWNLOAD_DIR}/sm-hosties-${HOSTIES_VERSION}.zip" "$HOSTIES_SHA256"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
unzip -q "${DOWNLOAD_DIR}/sm-hosties-${HOSTIES_VERSION}.zip" -d "$tmp"
# The zip may or may not have a top-level folder: find the one that holds addons/.
root="$(dirname "$(find "$tmp" -maxdepth 3 -type d -name addons | head -n1)")"
[ -d "$root/addons" ] || die "unexpected sm-hosties zip layout"
# Keep an existing hosties config on upgrades.
[ -f "$DEST/cfg/sourcemod/sm_hosties2.cfg" ] && rm -f "$root/cfg/sourcemod/sm_hosties2.cfg"
cp -a "$root/." "$DEST/"
log "installed SM_Hosties ${HOSTIES_VERSION}"

# 1b. Our own plugins (plugins/*.sp), compiled with SourceMod's x86-64 compiler
#     (as is on an x86_64 server, through box64 on ARM).
scripting="$DEST/addons/sourcemod/scripting"
run=(box64); [ "$(uname -m)" = x86_64 ] && run=()
for sp in "$HERE"/plugins/*.sp; do
  [ -f "$sp" ] || continue
  base="$(basename "$sp" .sp)"
  "${run[@]}" "$scripting/spcomp64" "$sp" "-i$scripting/include" "-o$DEST/addons/sourcemod/plugins/$base.smx" >/dev/null \
    || die "plugin $base did not compile"
  log "compiled plugin $base"
done

# 2. Server settings for jailbreak
install -m 644 "$HERE/cfg/jailbreak.cfg" "$DEST/cfg/jailbreak.cfg"
if ! grep -q '^exec jailbreak.cfg' "$DEST/cfg/server.cfg" 2>/dev/null; then
  printf '\n// added by Crisp Jailbreak\nexec jailbreak.cfg\n' >> "$DEST/cfg/server.cfg"
fi

# 3. Map cycle: only maps that are actually on the server (a missing map stops the rotation).
present=(); missing=()
while IFS= read -r m; do
  m="${m%%//*}"; m="$(echo "$m" | tr -d '[:space:]')"
  [ -n "$m" ] || continue
  if [ -f "$DEST/maps/$m.bsp" ]; then present+=("$m"); else missing+=("$m"); fi
done < "$HERE/mapcycle.txt"
if [ ${#present[@]} -gt 0 ]; then
  printf '%s\n' "${present[@]}" > "$DEST/cfg/mapcycle.txt"
  log "map cycle: ${present[*]}"
  sed -i "s/^MAP=.*/MAP=${present[0]}/" "${ETC_DIR}/${NAME}.env"
else
  warn "none of the jailbreak maps in mapcycle.txt are on the server yet"
fi
[ ${#missing[@]} -gt 0 ] && warn "not on the server (copy the .bsp into $DEST/maps/): ${missing[*]}"

chown -R "$SRCDS_USER:$SRCDS_USER" "$DEST"
if [ "${FASTDL:-0}" = 1 ]; then
  "${OPT_DIR}/scripts/fastdl-sync.sh" "$NAME"
fi

# 4. Helper services: Discord reports and website stats.
CJ_DIR=/opt/crisp-jailbreak
CJ_ETC=/etc/crisp-jailbreak
rm -rf "${CJ_DIR:?}/tools"; mkdir -p "$CJ_DIR" "$CJ_ETC" "/srv/srcds/crisp-stats/$NAME"
cp -R "$HERE/tools" "$CJ_DIR/tools"
chown "$SRCDS_USER:$SRCDS_USER" "/srv/srcds/crisp-stats/$NAME"
chown "root:$SRCDS_USER" "$CJ_ETC"; chmod 750 "$CJ_ETC"
for f in "$CJ_ETC"/*.txt; do [ -f "$f" ] && { chown "root:$SRCDS_USER" "$f"; chmod 640 "$f"; }; done
# A2S from 127.0.0.1 gets no answer from srcds: use the address of the outgoing interface.
addr="$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')"
publish=""
[ -n "$STATS_REPO" ] && publish="--github-repo ${STATS_REPO} --github-token-file ${CJ_ETC}/github-token.txt"
cat > "$CJ_ETC/$NAME.env" <<EOF
# Written by Crisp Jailbreak install.sh. Re-run it to change.
STATS_SERVER=${addr:-127.0.0.1}:${PORT}
STATS_PUBLISH=${publish}
EOF
install -m 644 "$HERE/systemd/crisp-reports@.service" /etc/systemd/system/crisp-reports@.service
install -m 644 "$HERE/systemd/crisp-stats@.service" /etc/systemd/system/crisp-stats@.service
systemctl daemon-reload
systemctl enable "crisp-reports@${NAME}" "crisp-stats@${NAME}" >/dev/null 2>&1
systemctl restart "crisp-reports@${NAME}" "crisp-stats@${NAME}"
log "helpers: crisp-reports@${NAME} (Discord, needs ${CJ_ETC}/discord-webhook.txt), crisp-stats@${NAME}$([ -n "$STATS_REPO" ] && printf ' (publishes to %s)' "$STATS_REPO")"

systemctl restart "srcds@${NAME}"
log "jailbreak setup done. Tune last requests in $DEST/cfg/sourcemod/sm_hosties2.cfg (created on first start)."
