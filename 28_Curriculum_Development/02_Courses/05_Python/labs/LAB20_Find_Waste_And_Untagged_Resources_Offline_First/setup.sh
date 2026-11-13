#!/usr/bin/env bash
# C05-LAB20 setup: working directory with the starter cloudaudit.py and tests, the seed script and a venv with
# pinned boto3, moto and pytest. Nothing is created in any AWS account: moto is a local fake.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB20_DIR:-$HOME/c05-lab20}
PYTHON=${PYTHON:-python3}
mkdir -p "$base/work/tests"
[[ -f $base/work/cloudaudit.py ]] || cp "$here/files/start/cloudaudit.py" "$base/work/cloudaudit.py"
[[ -f $base/work/tests/test_audit.py ]] || cp "$here/files/start/tests/test_audit.py" "$base/work/tests/test_audit.py"
cp "$here/files/seed.py" "$base/seed.py"
[[ -d $base/.venv ]] || "$PYTHON" -m venv "$base/.venv"
if [[ -x $base/.venv/bin/python ]]; then py=$base/.venv/bin/python; else py=$base/.venv/Scripts/python.exe; fi
"$py" -m pip install --quiet --disable-pip-version-check -r "$here/files/requirements.txt"
cat <<EOF
ready in $base
fake-AWS environment for every shell you use in this lab:
  export AWS_ENDPOINT_URL=http://127.0.0.1:5199 AWS_ACCESS_KEY_ID=testing AWS_SECRET_ACCESS_KEY=testing AWS_DEFAULT_REGION=eu-west-1
  export AWS_CONFIG_FILE=$base/no-config AWS_SHARED_CREDENTIALS_FILE=$base/no-credentials AWS_EC2_METADATA_DISABLED=true
EOF
