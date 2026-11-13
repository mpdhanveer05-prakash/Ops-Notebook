#!/usr/bin/env bash
# C10-LAB03 reference solution: writes a worked CALMS assessment into the working folder.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab03}"
[ -f "$LAB_DIR/case_file.md" ] || bash "$HERE/setup.sh"
cat > "$LAB_DIR/scores.csv" <<'EOT'
dimension,score,evidence
culture,1,"Developers throw code over the wall and expect us to make it work."
automation,2,"Builds are made on a developer's laptop and copied to the servers by that engineer."
lean,2,"We finish a feature in about three weeks and then it sits."
measurement,1,"Nobody tracks the time from a commit to production, the share of releases that cause an incident, or the time to restore service."
sharing,2,"The channel was closed after three weeks."
EOT
cat > "$LAB_DIR/westrum.md" <<'EOT'
classification: bureaucratic

Evidence:
- "The developer did not follow the change procedure and did not update the release document." Failure leads to justice: the review asks who broke the procedure, not why the system allowed the gap.
- "Operations owns the servers, and I have never seen the production configuration." Responsibilities are compartmented.
- "Not my department." A rule-oriented answer that stops a useful idea at a boundary.
- "I was told to put it in the defect tool" and the 212 open defects: messengers are tolerated but their information is neglected, which is the bureaucratic pattern rather than the pathological one (nobody is punished for speaking, nothing happens).

Note for the head of engineering:
Start with measurement and the incident review, because they are cheap and they change what everyone can see. Record the commit and deploy dates for every change from next week and publish the median lead time and the share of releases that needed a hot-fix; the release calendar already shows that five of the last six releases had two or more hot-fixes within a week, and nobody tracks it. At the same time run the next incident review in a blameless way and share it with both departments, so people see that bringing bad news no longer leads to retraining. These two steps need no budget and no new tools, and they create the evidence needed to argue for automating the build and release. After a quarter, look for three things: lead time and failure rate on the monthly report, an incident report that names system causes instead of a person, and engineers raising problems earlier, for example failing tests mentioned before the release rather than after.
EOT
cat > "$LAB_DIR/improvements.csv" <<'EOT'
dimension,action,owner,days,measure
measurement,"Start recording the date of every commit and production deploy and report median lead time and change failure rate each month",Head of Development with the operations lead,30,"Both figures appear on the monthly report and are discussed in a retrospective"
automation,"Build every release in a CI server from the repository and deploy with a script instead of the 31-page document and the laptop build",Operations lead with two developers,60,"Zero manual build steps in the next release and release duration under 4 hours"
culture,"Replace the review-board wording with a blameless review that asks what made the missing database setting possible and publish the findings to both departments",Head of Operations,45,"The next incident report lists contributing system factors and no individual blame"
sharing,"Reopen the shared developer and operations chat channel with the director's approval and add a fortnightly joint release review",Product owner,14,"Channel is active and the review has been held at least twice"
EOT
echo "Reference solution written to $LAB_DIR"
