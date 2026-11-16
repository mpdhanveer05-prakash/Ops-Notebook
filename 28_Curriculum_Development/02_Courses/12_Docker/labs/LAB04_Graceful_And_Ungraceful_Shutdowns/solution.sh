#!/usr/bin/env bash
# C12-LAB04 reference solution: builds both images, measures the stops, records the crash loop, writes results.txt and explanation.md.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab04}"
[ -f "$LAB_DIR/Dockerfile.exec" ] || { echo "run setup.sh first" >&2; exit 1; }
cd "$LAB_DIR"
docker build -q -f Dockerfile.shell -t c12-lab04:shell .
docker build -q -f Dockerfile.exec  -t c12-lab04:exec  .
IFS=, read -r _ shell_s shell_c <<< "$(./measure_stop.sh shell c12-lab04:shell)"
IFS=, read -r _ exec_s exec_c   <<< "$(./measure_stop.sh exec c12-lab04:exec)"
IFS=, read -r _ init_s init_c   <<< "$(./measure_stop.sh shellinit c12-lab04:shell --init)"
docker rm -f c12-lab04-crash >/dev/null 2>&1 || true
docker run -d --name c12-lab04-crash --restart on-failure:2 alpine sh -c 'echo failing; exit 3' >/dev/null
for _ in $(seq 1 30); do
  [ "$(docker inspect --format '{{.State.Status}}' c12-lab04-crash)" = "exited" ] && [ "$(docker inspect --format '{{.RestartCount}}' c12-lab04-crash)" = "2" ] && break
  sleep 1
done
restarts="$(docker inspect --format '{{.RestartCount}}' c12-lab04-crash)"
crash_code="$(docker inspect --format '{{.State.ExitCode}}' c12-lab04-crash)"
docker rm -f c12-lab04-crash >/dev/null
cat > results.txt <<EOF
shell_stop_seconds=$shell_s
shell_exit_code=$shell_c
exec_stop_seconds=$exec_s
exec_exit_code=$exec_c
init_stop_seconds=$init_s
init_exit_code=$init_c
restart_count=$restarts
crash_exit_code=$crash_code
EOF
cat > explanation.md <<'EXPL'
# Why the shell-form container needed the whole grace period

In the shell-form image the command is run as /bin/sh -c, so the shell is PID 1 and node is only its child. docker stop sends SIGTERM to PID 1. The kernel does not apply the default action to PID 1, and the shell has no handler, so the signal is ignored and never reaches node. Docker waited the full grace period and then sent SIGKILL, which cannot be ignored, so the exit code was 137.

In the exec-form image node is PID 1 and has a SIGTERM handler, so it closed its server and exited with code 0 almost at once. With --init, the small init program tini became PID 1, forwarded SIGTERM to the shell, and the shell, no longer being PID 1, was terminated by the default action.

For orders-api I would choose the exec form with a SIGTERM handler, because it is the only variant that lets the service finish in-flight orders before it exits, and I would add --init as a safety net for child processes.
EXPL
cat results.txt
