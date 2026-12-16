#!/bin/bash
# Creates MinkOS's groups and system users in the image at build time, from
# the sysusers.d declarations (system_files' ferret-*.conf and the packages').
# The same files stay in the image as the backup: systemd-sysusers re-creates
# anything missing at every boot.
#
# Fails the build if two declarations disagree (a different GID, say), and
# prints every group and user ferret-*.conf declares, as the image has them.

set -euo pipefail

shopt -s inherit_errexit

shopt -s nullglob
ours=(/usr/lib/sysusers.d/ferret-*.conf)
shopt -u nullglob
((${#ours[@]} > 0)) || { echo "no /usr/lib/sysusers.d/ferret-*.conf in the image" >&2; exit 1; }

# Ours first, explicitly, then every declaration on the system.
log=$(systemd-sysusers "${ours[@]}" 2>&1) || { printf '%s\n' "$log" >&2; exit 1; }
all=$(systemd-sysusers 2>&1) || { printf '%s\n' "$all" >&2; exit 1; }
log+=$'\n'$all
printf '%s\n' "$log"

if grep -qiE 'conflict' <<<"$log"; then
  echo "sysusers.d declarations conflict (see above): make ferret-*.conf match the package's line" >&2
  exit 1
fi

echo "Groups and users from ${ours[*]}:"
declared=$(cat "${ours[@]}")
while read -r type name rest; do
  case $type in
    g)
      entry=$(getent group "$name") || { echo "group $name was not created" >&2; exit 1; }
      echo "  group $entry"
      ;;
    u)
      entry=$(getent passwd "$name") || { echo "user $name was not created" >&2; exit 1; }
      echo "  user  $entry"
      ;;
    m)
      group=${rest%% *}
      members=$(getent group "$group") || members=""
      [[ ",${members##*:}," == *",$name,"* ]] || { echo "$name was not added to group $group" >&2; exit 1; }
      echo "  $name is in $group"
      ;;
    *) : ;;
  esac
done <<<"$declared"
