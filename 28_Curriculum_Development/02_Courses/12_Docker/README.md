# C12 Docker and Containerization

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons are not written yet. Nothing in this course has been tested end to end.
> Part C, DevOps engineering core · Level: beginner → intermediate · About 46 hours · 20 lessons · 20 labs

Containers are how almost every modern service is packaged and shipped, and they are the unit Kubernetes, CI
pipelines and cloud platforms work with. This course does not start with `docker run`: it starts by building a
container from Linux namespaces, cgroups and an overlay filesystem, so that everything Docker does afterwards has
an explanation. You then containerise the Brewbase Node.js and .NET services, run the whole seven-service Brewbase
system with Compose v2, publish images to registries, make them smaller and safer with measured evidence, and run
them rootless with Podman. From module 2 onward every module has a lab that starts from a broken environment.

## Who this course is for

- Learners who completed Linux (C02) and networking (C04) and are starting the DevOps engineering core
- Developers who already use Docker but want to understand images, layers, networks and security properly
- System administrators moving from VM-based deployments to containers
- Anyone heading to Kubernetes (C15), CI/CD (C11), DevSecOps (C21) or observability (C25), which all assume it

## What you will be able to do

- Explain and demonstrate how namespaces, cgroups v2 and overlayfs make a container
- Trace a `docker run` through the CLI, dockerd, containerd, the shim and runc, and read OCI image manifests
- Write cache-efficient, multi-stage Dockerfiles for Node.js and .NET services that run as non-root
- Connect containers on user-defined networks, publish ports safely and keep data in volumes
- Run, develop and test a seven-service application with Compose v2
- Publish images with an immutable tagging scheme and work within registry pull limits
- Shrink and harden images and prove the improvement with numbers
- Diagnose crashing containers, failing builds, broken networks and degraded Compose stacks
- Run the same workloads rootless with Podman and Quadlet

## How the course is organised

| Module | Title | Lessons | Hours (approx.) | Broken-environment lab |
|---|---|---|---|---|
| C12-M1 | What a container really is | L01-L03 | 5.75 | – (foundations) |
| C12-M2 | Running and inspecting containers | L04-L06 | 5.25 | LAB06 five containers that will not stay up |
| C12-M3 | Building images | L07-L10 | 8.0 | LAB10 the build that fails on Friday |
| C12-M4 | Networking and data | L11-L12 | 4.25 | LAB11 the API cannot reach its cache |
| C12-M5 | Multi-container applications with Compose v2 | L13-L15 | 6.5 | LAB15 orders stuck in PENDING |
| C12-M6 | Shipping images: registries, size and security | L16-L18 | 6.75 | LAB16 the deploy host cannot pull |
| C12-M7 | Beyond Docker: rootless engines and operating hosts | L19-L20 | 4.25 | LAB19 rootless service, LAB20 disk full |

Full lesson-by-lesson detail is in `Course_Syllabus.md` (generated from `syllabus.yaml`). Objectives are in
`Learning_Objectives.md`; optional external reading is in `Further_Reading.md`.

## Time

- Lessons and their in-lesson labs: about 41 hours
- Practical assignments and skill validations: about 5 hours
- Project P05 (Dockerized web application): about one week of part-time work on top

A realistic part-time pace is 6-8 hours a week for 6-7 weeks.

## Environment you need

- A computer with 8 GB RAM (16 GB recommended) and 40 GB free disk
- Ubuntu Server 24.04 LTS as a VM (VirtualBox, Hyper-V, UTM or Multipass), WSL2 or a native install
- A current Docker Engine with the Compose v2 and Buildx plugins (`docker compose`, not `docker-compose`)
- Optional desktop alternatives: Docker Desktop (check its licence terms if you work for a larger company),
  Rancher Desktop, Podman Desktop or Colima
- A Rocky Linux 9 VM for the Podman and SELinux lab (module 7)
- Tools installed during the course: Trivy, dive, jq, curl, Podman 5.x
- A free Docker Hub or GitHub account for the registry lab

Everything is free and local. No cloud account is needed. Low-spec machines can do modules 1-4 in a browser
playground such as iximiuz Labs or Killercoda (Play with Docker shut down in March 2026).

## How to study it

1. Do the modules in order; module 1 is the mental model the rest depends on.
2. Type the commands rather than pasting them, and read the expected output before you run each step.
3. In broken-environment labs, do not read the setup script. Start from the symptom, write down each hypothesis
   and the evidence for or against it, and finish with the short incident note the lab asks for.
4. Keep a results file for module 6: optimisation and hardening only count if you measured them.
5. Finish with the skill validations (C12-SV1 to SV3) and project P05.

Experienced learners can test out of modules: see `Prerequisites.md`.

## Where this course sits

- **Before:** C02 Linux Administration, C04 Networking (required); C09 Git and C06 Bash (recommended)
- **After:** C11 CI/CD (builds and pushes these images), C15 Kubernetes (runs them), C21 DevSecOps (signs and
  scans them in depth), C25 Observability (monitors them)

## Files in this folder

| File | What it is |
|---|---|
| `syllabus.yaml` | Source of truth for the course design |
| `Course_Overview.md` | Why this course matters, how it is taught, what is out of scope |
| `Prerequisites.md` | Required knowledge, self-assessment and skip guidance |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | Generated; do not edit |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | Filled in later phases |

## Status

Draft syllabus. Lessons, labs, diagrams and assessments are `planned`. Tool versions will be pinned and recorded
in each lab when it is written; nothing here has been executed or validated yet.
