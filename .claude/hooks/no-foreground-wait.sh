#!/bin/bash
#
# PreToolUse hook for the Bash tool.
# Blocks foreground commands that wait or poll, so long waits run in the background.
#
# Override: put the comment "# allow-foreground-wait" anywhere in the command.

input=$(cat)

# 1. Background commands are always fine.
run_in_background=$(jq -r '.tool_input.run_in_background // false' <<< "$input")
if [ "$run_in_background" = "true" ]; then
  exit 0
fi

command=$(jq -r '.tool_input.command // ""' <<< "$input")

# 2. Explicit override marker.
if grep -q '# allow-foreground-wait' <<< "$command"; then
  exit 0
fi

# 3. Wait/poll patterns to block.
patterns=(
  '(^|[^[:alnum:]_-])sleep[[:space:]]+[0-9]'    # sleep 20
  '(^|[[:space:]])watch[[:space:]]'             # watch <cmd>
  '--watch'                                     # gh pr checks --watch, etc.
  'gh run watch'
  'tail[[:space:]]+(-[a-zA-Z]*f|-F|--follow)'   # tail -f / -F / --follow
)
regex=$(IFS='|'; echo "${patterns[*]}")

if grep -Eq -- "$regex" <<< "$command"; then
  reason='Foreground wait/poll blocked (sleep, watch, --watch, tail -f).'
  reason+=' Rerun with run_in_background: true, or read logs/state once instead of polling.'
  reason+=' If a foreground wait is truly necessary or this is a false positive,'
  reason+=' add the comment "# allow-foreground-wait" to the command.'

  jq -n --arg reason "$reason" '{
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "deny",
      permissionDecisionReason: $reason
    }
  }'
fi

exit 0
