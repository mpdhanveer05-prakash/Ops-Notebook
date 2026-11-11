#!/usr/bin/env bash
# C01-LAB09 reference solution: the four fixes a learner makes, as a script. Ubuntu 24.04, no sudo.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c01-lab09}"
cd "$LAB_DIR"

# 1. menu-board: point the first line (shebang) at the Python that exists, found through PATH.
sed -i '1s|.*|#!/usr/bin/env python3|' apps/menu-board

# 2. stock-report: install the missing library where the program looks for it.
mkdir -p apps/lib
cp downloads/brewcalc.py apps/lib/brewcalc.py

# 3. open-shop: give the owner execute permission.
chmod u+x apps/open-shop

# 4. price-list: run it from the folder that contains data/prices.csv.
sed -i 's|^run_app price-list      "\$LAB"|run_app price-list      "$APPS"|' start-shop.sh

cat > fixes.txt <<'FIXES'
# C01-LAB09: after each app name, write one sentence: what caused the failure and what you changed.
menu-board: The shebang named /opt/brewbase/python3.9/bin/python3, which does not exist here (bad interpreter, exit 126), so I changed it to #!/usr/bin/env python3.
stock-report: Python raised ModuleNotFoundError because brewcalc.py was in downloads/ instead of apps/lib/, so I copied it into apps/lib/.
open-shop: The script had no execute permission (Permission denied, exit 126), so I added it with chmod u+x.
price-list: The relative path data/prices.csv was looked up from the wrong working directory, so I made start-shop.sh run it from the apps folder.
FIXES

./start-shop.sh
