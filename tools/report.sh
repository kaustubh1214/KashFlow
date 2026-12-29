#!/bin/bash
# Runs a check. If it fails, the reason also goes on the run's own page.
"$@" 2>&1 | tee /tmp/output.txt
code=${PIPESTATUS[0]}
[ "$code" = 0 ] && exit 0
important=$(grep -aA8 'went wrong' /tmp/output.txt; grep -avE '✅|info •' /tmp/output.txt | grep -aE 'error •|warning •|Error|Expected|Actual|Which:|Exception|overflowed|❌|\[E\]|(lib|test|screens)/[a-z_/]+\.dart' | awk '!seen[$0]++')
text=$(printf '%s' "${important:-$(cat /tmp/output.txt)}" | head -c 3800)
text=${text//'%'/'%25'}
echo "::error::${text//$'\n'/'%0A'}"
exit "$code"
