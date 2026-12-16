#!/bin/bash
# Opt-in: adds (or refreshes) an "Appearance > Lock Designs" row in the
# Omarchy menu that opens the Lock Designs picker, by splicing
# extensions/omarchy-menu.snippet.jsonc into your own
# ~/.config/omarchy/extensions/omarchy-menu.jsonc. Nothing in the plugin runs
# this for you; run it yourself, and again after an update if the snippet
# changes.
#
# The menu parents a row from its dotted id, so the key has to name a menu
# that exists. Omarchy 4.5 renamed Style to Appearance: the id is
# `appearance` and `style` is only an alias, which means `style.lockscreen`
# has no parent and the row never shows. The snippet carries
# `appearance.lockscreen`. When the installed menu's top-level id is still
# `style` (Omarchy 4.0), this script rewrites that key to `style.lockscreen`.
# Before splicing it drops both keys, and the older `style.lock-designs` key,
# so a re-run replaces the row instead of adding a second one. The row runs
# `omarchy-shell lock explore`, which this plugin answers.
#
#   tools/install-menu-entries.sh            # add or refresh the row
#   tools/install-menu-entries.sh --remove   # drop it again
set -euo pipefail

REMOVE=0
[[ ${1:-} == "--remove" ]] && REMOVE=1

PLUGIN_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
SNIPPET="$PLUGIN_DIR/extensions/omarchy-menu.snippet.jsonc"
TARGET="$HOME/.config/omarchy/extensions/omarchy-menu.jsonc"

[[ -f $SNIPPET ]] || { echo "Missing $SNIPPET" >&2; exit 1; }

# `appearance` when that menu exists, including when `style` is also present
# as a leftover. `style` only when that is the menu's own id. No menu file
# means a current Omarchy, whose menu is Appearance.
menu_parent() {
  local menu="" candidate
  if [[ -n ${OMARCHY_PATH:-} ]]; then
    candidate="${OMARCHY_PATH}/default/omarchy/omarchy-menu.jsonc"
    [[ -f "$candidate" ]] && menu=$candidate
  fi
  if [[ -z $menu ]]; then
    candidate=/usr/share/omarchy/default/omarchy/omarchy-menu.jsonc
    [[ -f "$candidate" ]] && menu=$candidate
  fi
  if [[ -n $menu ]] && grep -qE '^[[:space:]]*"style"[[:space:]]*:' "$menu" \
      && ! grep -qE '^[[:space:]]*"appearance"[[:space:]]*:' "$menu"; then
    echo style
    return
  fi
  echo appearance
}

if (( REMOVE )); then
  [[ -f $TARGET ]] || { echo "No $TARGET, nothing to remove"; exit 0; }
else
  mkdir -p "$(dirname "$TARGET")"
  if [[ ! -f $TARGET ]]; then
    printf '{\n}\n' > "$TARGET"
  fi
fi

PARENT=$(menu_parent)
if [[ $PARENT == style ]]; then
  ROW="Style > Lock Designs"
else
  ROW="Appearance > Lock Designs"
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

# Drop the rows this plugin owns or supersedes (the key for the installed
# menu, the key an earlier version of this installer wrote, and
# `style.lock-designs`), then splice the snippet in before the closing brace.
# The snippet's key is rewritten to the parent chosen above. The row before
# the splice point gets a trailing comma if it lacks one; JSONC tolerates a
# trailing comma on the last row, never a missing one between rows.
awk -v snippet="$SNIPPET" -v remove="$REMOVE" -v parent="$PARENT" '
  /^[[:space:]]*"style\.lockscreen"[[:space:]]*:/ { next }
  /^[[:space:]]*"style\.lock-designs"[[:space:]]*:/ { next }
  /^[[:space:]]*"appearance\.lockscreen"[[:space:]]*:/ { next }
  { lines[++n] = $0 }
  END {
    close_at = 0
    for (i = n; i >= 1; i--) if (lines[i] ~ /^}[[:space:]]*$/) { close_at = i; break }
    if (close_at == 0) { for (k = 1; k <= n; k++) print lines[k]; exit }
    if (remove) {
      # The row that is now last must not end with a comma.
      for (j = close_at - 1; j >= 1; j--) {
        if (lines[j] ~ /^[[:space:]]*$/ || lines[j] ~ /^[[:space:]]*\/\//) continue
        sub(/,[[:space:]]*$/, "", lines[j])
        break
      }
      for (k = 1; k <= n; k++) print lines[k]
      exit
    }
    for (j = close_at - 1; j >= 1; j--) {
      if (lines[j] ~ /^[[:space:]]*$/ || lines[j] ~ /^[[:space:]]*\/\//) continue
      if (lines[j] !~ /[,{][[:space:]]*$/) lines[j] = lines[j] ","
      break
    }
    for (k = 1; k < close_at; k++) print lines[k]
    while ((getline line < snippet) > 0) if (line !~ /^[[:space:]]*\/\//) {
      gsub(/"appearance\.lockscreen"/, "\"" parent ".lockscreen\"", line)
      print line
    }
    for (k = close_at; k <= n; k++) print lines[k]
  }
' "$TARGET" > "$tmp"
mv "$tmp" "$TARGET"
trap - EXIT

if (( REMOVE )); then
  echo "Removed the $ROW row from $TARGET"
else
  echo "Added $ROW to $TARGET"
fi
echo "The shell watches this file, so the menu should update within a second or two."
