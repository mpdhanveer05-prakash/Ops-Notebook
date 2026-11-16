# C12-L01 Install a container engine and run your first services: reference solution and marking notes

`labs/LAB01_Install_A_Container_Engine_And_Run_Your_First_Services/solution.sh` produces `evidence.txt` and a sample `recommendation.md` automatically. The commands behind it:

```bash
docker run -d --name c12-lab01-web -p 8080:80 nginx
docker inspect --format '{{.State.Pid}}' c12-lab01-web      # container_pid
ps -o comm= -p <PID>                                         # container_comm: nginx
ps -o comm= -p "$(ps -o ppid= -p <PID> | tr -d ' ')"         # parent_comm: containerd-shim
curl -s -o /dev/null -w '%{http_code}' http://localhost:8080 # http_status: 200
```

Version fields are the first output line of `docker --version`, `docker compose version` and `docker buildx version`. The exact numbers differ on every machine; the checker only tests the shape.

## Marking notes

| Requirement | What a good answer shows |
|---|---|
| Install | Engine, Compose v2 and Buildx from Docker's repository; no `docker.io` package mixed in; no `version:` or `docker-compose` (v1) usage |
| Service | Container named `c12-lab01-web` returns 200 on the chosen port |
| Evidence | PID is live and equals `docker inspect`; process name `nginx`; parent is a containerd shim |
| Group answer | States that the daemon runs as root and that a group member can start a container that mounts the host filesystem; concludes the group is root-equivalent |
| Recommendation | Names one Brewbase service for containers and one VM case; gives one risk and a mitigation; 120 to 200 words; no claims about measured speed unless the learner measured it |
| Cleanup | `check.sh --cleaned` passes; other containers on the machine untouched |

## Common deductions

- Claiming containers are "as isolated as VMs" or "lightweight VMs".
- Saying the container has its own kernel.
- Recording a PID from an earlier container (the live check catches this).
- Using `docker rm -f $(docker ps -aq)` on a shared machine: the lab removes only its own containers by name.
