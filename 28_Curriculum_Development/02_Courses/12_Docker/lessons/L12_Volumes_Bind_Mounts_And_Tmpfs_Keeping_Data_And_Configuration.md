---
id: C12-L12
course: C12
module: C12-M4
title: Volumes, bind mounts and tmpfs - keeping data and configuration
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C12-L11]
environment: local-containers
cost: "Free. Docker Engine and public images on a Linux machine or VM; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "tar"]
diagrams: [C12-D10]
labs: [C12-LAB12]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Volumes, bind mounts and tmpfs - keeping data and configuration

## 1. Lesson introduction

On Friday afternoon a Brewbase engineer upgrades the staging database by removing the PostgreSQL container and starting a new one from a newer image. The application comes back, the health check is green, and the orders table is empty. Three weeks of test orders are gone. Nothing was misconfigured in any obvious way: containers are disposable by design, and the database files lived inside the container that was thrown away.

The opposite mistake is just as common. A developer bind-mounts the project folder into a container so that code edits show up immediately, the container runs as a non-root user for safety, and the application fails with `Permission denied` on files the developer can read perfectly well on the host.

Both problems come from the same question that every containerised service must answer: **where does this data live, and who owns it?** Docker gives you three answers (volumes, bind mounts and tmpfs mounts), each with a different lifetime and a different owner. In this lesson you learn what each is for, run PostgreSQL so that its data survives the loss of its container, back it up and restore it with a throwaway container, and resolve the ownership conflicts that appear when a non-root container meets host files.

**The problem this lesson solves:** losing data when a container is replaced, and fighting file permissions between the host and a container, because the storage choice and the ownership were never decided on purpose.

## 2. Prerequisites

- [C12-L11](L11_Container_Networking_Port_Publishing_And_Service_Discovery.md): running and inspecting containers and attaching them to networks.
- C02: Linux file ownership and permissions (`ls -l`, `chown`, `chmod`, numeric user and group ids).
- A Linux machine with Docker Engine; `tar` and `id` available on the host.

**Self-check:**

1. What does `ls -ln` show instead of user names? (Numeric user and group ids.)
2. A process runs as user id 10001. A file is owned by user 1000 with mode `640`. Can the process read it? (No: it is neither the owner nor in the owning group, and "others" have no permission.)
3. What happens to a container's filesystem changes when the container is deleted? (They are lost: they lived in the container's writable layer.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose between named volumes, bind mounts and tmpfs mounts for data, configuration, source code and secrets.
2. Run PostgreSQL with a named volume and prove its data survives container replacement.
3. Back up and restore a volume using a throwaway container and `tar`.
4. Resolve UID/GID ownership conflicts between host bind mounts and non-root containers.

## 4. Conceptual explanation

### 4.1 The writable layer, and why data in it is lost

An image is a stack of read-only layers. When a container starts, Docker adds one thin **writable layer** on top (lesson C12-L02 showed how overlayfs does this). Every file the container creates or changes lands in that layer. Two properties follow:

- It belongs to **one container**. `docker rm` deletes the container and its layer, with everything in it.
- It is slower and more awkward than a real filesystem for heavy writes, because every write passes through the union filesystem, and the data cannot be shared with another container or with the host.

So the writable layer is for scratch files and caches you can rebuild. Anything you must keep, or share, belongs in a mount: a place where the container sees a directory that is **not** part of its layer.

### 4.2 The three kinds of mount

| | Named volume | Bind mount | tmpfs mount |
|---|---|---|---|
| What it is | A directory created and managed by Docker (on a Linux Engine host, under Docker's data directory) | A path on the host that you choose, mapped into the container | A memory-backed filesystem |
| Created by | `docker volume create`, or automatically on first use | You: the path must exist (with `--mount`) | The container start |
| Survives `docker rm` | Yes | Yes (it is just host files) | No: gone at container stop |
| Initial content | Copied from the image's content at that path when the volume is empty | Whatever is on the host, hiding what the image had at that path | Empty |
| Ownership | Initially the image's ownership at that path | The host files' numeric uid and gid, unchanged | Root, or as set by options |
| Typical use | Databases, uploaded files, anything the application owns | Source code in development, configuration files from the host | Temporary files, secrets that must not touch disk |
| Portable between hosts | Yes, through backup and restore | Only if the path exists there | No |

Two further details save hours. First, a bind mount **hides** whatever the image had at the target path: mount an empty host directory over `/app` and the application disappears from the container's view. Second, a volume that is **empty** at first use takes a copy of the image's files at that path (including their ownership); a bind mount never does.

### 4.3 Named, anonymous and local-driver volumes

A **named volume** has a name you choose (`pgdata`) and is reused by name. An **anonymous volume** is created when an image declares a `VOLUME` instruction and you do not name one: it gets a random identifier, is easy to lose track of, and accumulates. The `postgres` image, for example, declares a volume at its data directory, so a container started without `-v` silently gets an anonymous volume holding the database.

Volumes are managed by **drivers**. The default `local` driver stores data on the host's disk. It accepts options that let a volume be backed by something else, for instance an NFS share or a tmpfs (`docker volume create --driver local --opt type=nfs --opt o=addr=...,rw --opt device=:/export/path name`). Plugin drivers can store volumes on network or cloud storage. This course uses only `local`; recognise that "volume" is an abstraction, and its storage can be somewhere else.

You can see where a volume lives:

```bash
docker volume inspect pgdata --format '{{.Mountpoint}}'
```

On Docker Engine for Linux this is a path such as `/var/lib/docker/volumes/pgdata/_data`. Treat that path as an implementation detail: do not edit files there by hand. On Docker Desktop the path is inside a hidden virtual machine, which is one reason to reach volume content through containers (as the backup technique below does) rather than through the host filesystem.

### 4.4 `-v` versus `--mount`

There are two syntaxes for the same thing.

```bash
# short form, colon-separated: source:target[:options]
docker run -v pgdata:/var/lib/postgresql/data postgres:17
docker run -v "$PWD/config:/config:ro" alpine

# long form, key=value pairs: explicit and self-documenting
docker run --mount type=volume,source=pgdata,target=/var/lib/postgresql/data postgres:17
docker run --mount type=bind,source="$PWD/config",target=/config,readonly alpine
docker run --mount type=tmpfs,target=/run/scratch,tmpfs-size=67108864 alpine
```

Prefer `--mount` when you teach, review or write scripts. It is explicit about the type, and it behaves more safely: with `-v`, if the host path of a bind mount does not exist, Docker **creates it as a directory owned by root**, which hides typing errors and produces root-owned directories in your project; with `--mount type=bind`, a missing source is an error. For tmpfs, `--tmpfs /tmp:rw,size=64m` is the short flag. In Compose (next lessons) the same ideas appear as `volumes:` entries in short syntax (`pgdata:/var/lib/postgresql/data`) or long syntax (`type: volume`).

Add `:ro` (short form) or `readonly` (long form) to mount a path read-only. This is the right default for configuration the container must read but never change: a compromised or buggy process cannot rewrite it, and a write attempt fails loudly with `Read-only file system`.

### 4.5 PostgreSQL as the worked example

The official `postgres` image shows every point of this lesson at once.

- **Data directory.** The server keeps its files in a directory given by the environment variable `PGDATA`. In the 17 series of the image the default is `/var/lib/postgresql/data`, and that is the path you mount a volume on. Newer majors of the official image changed this layout (the data directory moved to a version-specific subdirectory and the documented mount point moved one level up); check the "Where to store data" section of the image's documentation for the version you run. This course uses version 17 so that the path is stable.
- **First-start initialisation.** If the data directory is **empty** when the container starts, the entrypoint runs `initdb`, creates the user and database named by `POSTGRES_USER`, `POSTGRES_PASSWORD` and `POSTGRES_DB`, and then runs every `*.sql`, `*.sql.gz` or `*.sh` file in `/docker-entrypoint-initdb.d`, in alphabetical order. If the directory already contains a database, none of that happens: the password variable is ignored, and the init scripts do **not** run again. This explains two common surprises ("I changed `POSTGRES_PASSWORD` and the old password still works", "my seed script did not run").
- **Version upgrades.** Replacing a container with a newer **patch** release of the same major version (`17.2` to `17.6`, or the floating `17` tag) works with the same data: the file format is compatible within a major version. Moving to a new **major** version needs a dump and restore or `pg_upgrade`; pointing a new major at an old data directory fails.
- **Passwords.** Compose secrets (lesson C12-L14) can provide the password as a file through `POSTGRES_PASSWORD_FILE`.

### 4.6 Backing up and restoring a volume

A volume is just a directory, and a throwaway container can read it. The technique has three ingredients: mount the volume into a small container, mount a host directory next to it for the output, and run `tar`.

```bash
# backup: volume (read-only) -> archive on the host
docker run --rm -v pgdata:/data:ro -v "$PWD/backup:/backup" alpine tar czf /backup/pgdata.tgz -C /data .

# restore: archive -> an empty volume
docker volume create pgdata
docker run --rm -v pgdata:/data -v "$PWD/backup:/backup:ro" alpine tar xzf /backup/pgdata.tgz -C /data
```

`-C /data .` makes the archive hold the directory's contents with relative paths, so it can be extracted into any volume. `tar` running as root inside the container preserves the numeric owners of the files, which is what PostgreSQL needs (its files belong to the image's `postgres` user).

A file-level copy of a **running** database can be inconsistent, because files change while you read them. For PostgreSQL, either stop the container first (as in the lab) or use a logical dump with `pg_dump`, which produces a consistent snapshot of a live database: `docker exec db pg_dump -U brewbase brewbase > brewbase.sql`. A real backup procedure also stores the archive somewhere else and **tests the restore**; a backup you have never restored is a hope, not a backup.

### 4.7 Ownership: UID and GID across the container boundary

The kernel knows users only as numbers. A file owned by "alice" is, to the kernel, a file owned by uid 1000; the name comes from `/etc/passwd`, which differs between the host and each container. Bind mounts keep the host's numbers unchanged, so the question is always: **does the number of the process in the container have permission on the file's number?**

A typical failure:

1. The image runs its application as user 10001 (a good practice from lesson C12-L07).
2. The developer bind-mounts `./config` from the host. The files belong to the developer's uid 1000, mode `600` or directory mode `700` (`umask` or a security setting made them private).
3. The process, uid 10001, is neither owner nor in the group, so every read fails with `Permission denied`.

Remedies, in order of preference:

- **Fix the host files' permissions to match the need:** for read-only configuration, readable by others (`chmod 755` on the directory, `chmod 644` on the files) is usually appropriate because the data is not secret; for secrets use Compose secrets or tmpfs, not world-readable files.
- **Match the identities:** run the container with `--user $(id -u):$(id -g)` for development, so the process has your numbers on your files (Compose: `user:`). Do not do this in production images, where the user should be a fixed, documented id.
- **Own the directory in the image:** for a path the application writes, create and `chown` it during the **build** (`RUN mkdir /data && chown 10001:10001 /data`). A new named volume mounted there inherits that ownership at first use (section 4.2), which is why named volumes avoid most problems.
- **Fix at start-up in an entrypoint** (`chown -R` then drop privileges): last resort. It runs on every start, can be slow on large volumes, and requires the container to start as root.
- Never "fix" it with `chmod 777` or `--privileged`.

**User namespace remapping** and rootless engines (lesson C12-L19) change the mapping between container and host ids; when they are in use, the numbers you see on the host differ from those in the container. Know that the mapping exists; it is not needed for the labs here.

### 4.8 SELinux labels on bind mounts

On RHEL-family hosts (Rocky Linux, Fedora) with SELinux enforcing, a container process has a security label that may not be allowed to read arbitrary host directories. A bind mount can then fail with `Permission denied` even though the ordinary permissions are correct. The fix is to ask the engine to relabel the path:

- `:z` labels the content as shared among containers.
- `:Z` labels it as private to this container.

Example: `-v "$PWD/config:/config:ro,Z"`. Use them only on directories made for this purpose: relabelling a home directory or `/etc` can break other things. On Ubuntu (which uses AppArmor) the flags are not needed.

### 4.9 Cleaning up without destroying data

Volumes accumulate, and the commands to remove them are dangerous because a volume holds state:

- `docker volume ls` lists volumes; `docker volume ls -f dangling=true` lists those no container references.
- `docker volume rm <name>` deletes one volume and its data, permanently.
- `docker volume prune` deletes **unused** volumes. In recent Docker versions it removes only unused **anonymous** volumes by default; with `-a` (`--all`) it also deletes unused **named** volumes, including your stopped database's data. `docker system prune --volumes -a` goes further still.
- "Unused" means "not referenced by any container, running **or stopped**". If you remove the stopped database container first, its named volume becomes "unused", and a later `prune -a` removes your data.

Rules of thumb: name every volume that matters; read the list `prune` would delete before confirming; keep backups; never run `prune -a` on a host you did not set up yourself.

## 5. Architecture and working principles

### 5.1 One filesystem tree, several sources

```mermaid
%% C12-D10 Where container data lives: layer, volume, bind mount, tmpfs
%% Used in: C12-L12. Alt text: One running container at the centre with four storage locations around it: its writable layer that disappears with the container, a named volume managed by Docker, a bind mount of a host directory, and a tmpfs mount that lives only in memory; the lifetimes and typical uses are written beside each.
flowchart TB
    c["Running container (process sees one filesystem tree)"]
    layer["Writable layer on top of the read-only image layers<br/>lifetime: removed with the container<br/>use: scratch files, never data you need"]
    vol["Named volume (managed by Docker, under Docker's data directory)<br/>lifetime: until docker volume rm<br/>use: databases, anything that must outlive containers"]
    bind["Bind mount (a path you choose on the host)<br/>lifetime: the host files themselves<br/>use: source code in development, read-only configuration"]
    tmp["tmpfs mount (host memory only)<br/>lifetime: until the container stops<br/>use: secrets in transit, temporary working space"]
    c --- layer
    c ---|"/var/lib/postgresql/data"| vol
    c ---|"/config (read-only)"| bind
    c ---|"/run/scratch"| tmp
    layer -. "docker rm: data lost" .-> gone["gone"]
    vol -. "docker rm: data survives" .-> kept["still there"]
    tmp -. "docker stop: data lost" .-> gone
    classDef lost fill:#fecaca,stroke:#991b1b,color:#1c1917
    classDef kept fill:#bbf7d0,stroke:#166534,color:#1c1917
    class layer,tmp,gone lost
    class vol,bind,kept kept
```

*Figure C12-D10. Four places a containerised process can write, and what happens to each when the container goes away.*

How to read it:

1. The process in the container sees a single directory tree. Most of it comes from the image's read-only layers with the writable layer on top.
2. A mount replaces one directory of that tree with something else. The database directory is a **named volume**: its content lives outside the container's layer, under Docker's control.
3. `/config` is a **bind mount** of a host directory, read-only: the container sees the host's files, and cannot change them.
4. `/run/scratch` is a **tmpfs**: memory, never written to disk by the container.
5. When the container is removed, the writable layer and the tmpfs content are gone. The volume and the host directory remain. Any path **not** covered by a mount behaves like the writable layer.

*Alt text: One running container at the centre with four storage locations around it: its writable layer that disappears with the container, a named volume managed by Docker, a bind mount of a host directory, and a tmpfs mount that lives only in memory; the lifetimes and typical uses are written beside each.*

### 5.2 Inspecting what a container really mounts

```bash
docker inspect c12l12-db --format '{{json .Mounts}}' | python3 -m json.tool
```

Each entry shows `Type` (`volume`, `bind`, `tmpfs`), `Source` (volume name or host path), `Destination` (path inside the container), `Mode` and `RW` (`false` for read-only). This is the first command to run whenever "the data is gone" or "the file is not there": the mount list shows exactly what is attached.

Also useful:

```bash
docker volume ls
docker volume inspect pgdata
docker system df -v        # lists volumes with the disk space each uses and whether any container uses it
```

### 5.3 Decision guide

| You need to... | Use | Why |
|---|---|---|
| Keep database files across container replacement | Named volume | Lifetime independent of the container; correct ownership from the image |
| Give a container configuration from the host | Bind mount, read-only | The host file is the source of truth; `ro` prevents tampering |
| See code edits immediately while developing | Bind mount (or Compose Watch, lesson C12-L14) | The container sees the host files live |
| Hold a secret or scratch space that must not reach disk | tmpfs, or Compose secrets (mounted as files under `/run/secrets`) | Memory-only, removed at stop |
| Share data between two containers on the same host | A named volume mounted in both | One copy; mind concurrent writers |
| Move data to another host | Backup and restore (or a network volume driver) | Volumes are local to the Docker host by default |
| Cache that can be rebuilt | The writable layer, or a tmpfs | No need to protect it |

A rule that prevents most incidents: **if losing the directory would hurt, it must be a mount, and the mount must be named and backed up.**

### 5.4 What happens when you replace a PostgreSQL container

Follow the sequence that the lab performs:

1. `docker run ... -v pgdata:/var/lib/postgresql/data postgres:17.2` creates the volume (if needed), mounts it, finds it empty, runs `initdb`, creates the database and runs the seed script from `/docker-entrypoint-initdb.d`.
2. `docker rm -f db` removes the container. The volume is untouched.
3. `docker run ... -v pgdata:... postgres:17` starts a new container with a newer image. The data directory is **not empty**, so the entrypoint skips initialisation and starts the server on the existing files. The seed script does not run again, and the data is the same.
4. If the new image were a different **major** version, step 3 would fail with a message that the data directory was initialised by a different version. That is correct behaviour: the on-disk format changed.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The upgrade that "lost" the data.** A team changes the image tag in a Compose file from one minor version to the next and runs `docker compose down -v` out of habit before `up`. The `-v` flag removes the named volumes of the project. The database restarts empty. The habit "down -v to start clean" is fine for a throwaway test stack and destructive for anything with state; write the safe command into the runbook and the dangerous one into the reset script of the test stack only.

**The anonymous volume pile-up.** A CI host runs jobs that start PostgreSQL containers without naming a volume. Each run leaves an anonymous volume behind; after a few weeks the disk is full of hundreds of orphans, none labelled. The team adds `--rm` and `-v` handling to the job template (`docker run --rm` removes anonymous volumes with the container) and a scheduled `docker volume prune` limited to anonymous volumes. They would not run `prune -a` on this host, because it also holds a named volume with a nightly cache.

**The config nobody could read.** A developer creates a configuration directory with `chmod 700` and mounts it into a container that runs as uid 10001. The application reports `Permission denied` on `/config/app.conf`. The developer's first instinct is `chmod 777`. The better fix is a mode that reads "others can read and traverse, nobody but the owner can write": directory `755`, file `644`, since the file is not secret, and the mount stays `:ro`. If the file had been a secret, a Compose secret or a tmpfs-mounted file would be the right tool.

**The restore drill.** Every Friday a scheduled job runs the backup container, copies the archive to another machine, restores it into a scratch volume, starts PostgreSQL on it and counts rows in a few tables. The result is posted to the team channel. Now and then the drill catches a backup that was incomplete. The routine is cheap; finding out during an outage is not.

## 7. Technical demonstration

All commands are for **Linux with Docker Engine**. Outputs are **illustrative**: they show the shape of what you will see and were not captured during authoring (the authoring machine had no Docker). Identifiers, sizes and times will differ.

### 7.1 Data in the writable layer is lost

```bash
docker run --name scratch alpine sh -c 'echo "order 1" > /data.txt'
docker cp scratch:/data.txt - | tar -xO         # the stopped container still has its layer
docker rm scratch
docker run --rm alpine cat /data.txt
```

```text
order 1
cat: can't open '/data.txt': No such file or directory
```

While the container exists (even stopped) its writable layer, and the file, are still there; `docker cp` can read it. After `docker rm`, a new container starts from the image and the file is gone. Mind the difference between a *stopped* container, which keeps its layer, and a *removed* one, which does not.

### 7.2 A named volume outlives the container

```bash
docker volume create demo
docker run --rm -v demo:/data alpine sh -c 'echo "order 1" > /data/orders.txt'
docker run --rm -v demo:/data alpine cat /data/orders.txt
docker volume inspect demo --format '{{.Name}} {{.Driver}} {{.Mountpoint}}'
```

```text
order 1
demo local /var/lib/docker/volumes/demo/_data
```

Both containers were removed (`--rm`); the volume and its file remain. Remove it when you are done: `docker volume rm demo`.

### 7.3 The three mount types side by side

```bash
mkdir -p /tmp/c12l12-cfg && echo "tax=0.08" > /tmp/c12l12-cfg/app.conf
docker run --rm \
  --mount type=volume,source=demo,target=/data \
  --mount type=bind,source=/tmp/c12l12-cfg,target=/config,readonly \
  --mount type=tmpfs,target=/run/scratch,tmpfs-size=67108864 \
  alpine sh -c 'df -h /data /config /run/scratch; echo ---; touch /config/x'
```

```text
Filesystem      Size  Used Available Use% Mounted on
/dev/sda1       ...   ...   ...       ..% /data
/dev/sda1       ...   ...   ...       ..% /config
tmpfs          64.0M      0     64.0M   0% /run/scratch
---
touch: /config/x: Read-only file system
```

The tmpfs line shows the size limit we set (67108864 bytes is 64 MiB: 64 x 1024 x 1024). The write to the read-only bind mount fails with `Read-only file system`, which is exactly the protection we asked for. Your device names and sizes will differ.

### 7.4 `-v` creates a missing host directory; `--mount` refuses

```bash
docker run --rm -v /tmp/c12l12-typo:/x alpine true ; ls -ld /tmp/c12l12-typo
docker run --rm --mount type=bind,source=/tmp/c12l12-typo2,target=/x alpine true
```

```text
drwxr-xr-x 2 root root 4096 ... /tmp/c12l12-typo
docker: Error response from daemon: invalid mount config for type "bind": bind source path does not exist: /tmp/c12l12-typo2
```

The first command silently created a root-owned directory (clean it up with `sudo rmdir /tmp/c12l12-typo`); the second reported the error you want. Prefer `--mount` in scripts.

### 7.5 PostgreSQL with a volume, replaced by a newer patch version

```bash
mkdir -p ~/c12-l12 && cd ~/c12-l12
cat > seed.sql <<'EOF'
CREATE TABLE orders (id serial PRIMARY KEY, item text NOT NULL, qty integer NOT NULL, status text NOT NULL DEFAULT 'PENDING');
INSERT INTO orders (item, qty, status) SELECT 'latte', 1, 'CONFIRMED' FROM generate_series(1, 25);
EOF
docker volume create pgdata
docker run -d --name db -e POSTGRES_USER=brewbase -e POSTGRES_PASSWORD=lab-only-password -e POSTGRES_DB=brewbase \
  -v pgdata:/var/lib/postgresql/data -v "$PWD/seed.sql:/docker-entrypoint-initdb.d/10-seed.sql:ro" postgres:17.2
docker logs db 2>&1 | grep -E "init process|ready to accept" | head
docker exec db psql -U brewbase -d brewbase -tAc 'SELECT count(*) FROM orders'
```

```text
/usr/local/bin/docker-entrypoint.sh: running /docker-entrypoint-initdb.d/10-seed.sql
LOG:  database system is ready to accept connections
25
```

(Right after start the server is still initialising; if `psql` says `the database system is starting up`, wait a few seconds and retry.) Now replace the container:

```bash
docker rm -f db
docker run -d --name db -e POSTGRES_USER=brewbase -e POSTGRES_PASSWORD=lab-only-password -e POSTGRES_DB=brewbase \
  -v pgdata:/var/lib/postgresql/data -v "$PWD/seed.sql:/docker-entrypoint-initdb.d/10-seed.sql:ro" postgres:17
docker logs db 2>&1 | grep -c "10-seed.sql"
docker exec db psql -U brewbase -d brewbase -tAc 'SELECT count(*) FROM orders'
```

```text
0
25
```

The seed script ran zero times in the second container (the data directory was not empty), and the rows are still there. The tag `17.2` is an example of an older patch release; if your registry mirror does not have it, any older 17.x tag demonstrates the same thing.

### 7.6 Backup, disaster, restore

```bash
docker stop db
mkdir -p backup
docker run --rm -v pgdata:/data:ro -v "$PWD/backup:/backup" alpine tar czf /backup/pgdata.tgz -C /data .
tar tzf backup/pgdata.tgz | head -3
docker rm -f db && docker volume rm pgdata
docker volume create pgdata
docker run --rm -v pgdata:/data -v "$PWD/backup:/backup:ro" alpine tar xzf /backup/pgdata.tgz -C /data
docker run -d --name db -e POSTGRES_USER=brewbase -e POSTGRES_PASSWORD=lab-only-password -e POSTGRES_DB=brewbase \
  -v pgdata:/var/lib/postgresql/data postgres:17
sleep 5; docker exec db psql -U brewbase -d brewbase -tAc 'SELECT count(*) FROM orders'
```

```text
./
./PG_VERSION
./base/
25
```

`PG_VERSION` at the top of the archive confirms you archived the data directory itself and not a parent folder. The count of 25 after restore matches the count before. The archive is a single file: copy it elsewhere, and you have a backup that is independent of this host.

### 7.7 The ownership problem and its fix

```bash
mkdir -p ~/c12-l12/config && echo "tax=0.08" > ~/c12-l12/config/app.conf
chmod 700 ~/c12-l12/config && chmod 600 ~/c12-l12/config/app.conf
ls -ln ~/c12-l12/config          # numeric owner and mode
docker run --rm --user 10001:10001 -v ~/c12-l12/config:/config:ro alpine cat /config/app.conf
```

```text
-rw------- 1 1000 1000 9 ... app.conf
cat: can't open '/config/app.conf': Permission denied
```

(Your uid may differ from 1000; `id -u` shows it.) The directory is mode `700` and owned by uid 1000, so uid 10001 cannot even traverse it. Fix the host permissions to what the data needs, and keep the mount read-only:

```bash
chmod 755 ~/c12-l12/config && chmod 644 ~/c12-l12/config/app.conf
docker run --rm --user 10001:10001 -v ~/c12-l12/config:/config:ro alpine cat /config/app.conf
```

```text
tax=0.08
```

For development you could instead run `--user "$(id -u):$(id -g)"`, which gives the process your numbers. A named volume avoids much of this, because a new volume starts with the ownership the image defines at that path. Check it with the PostgreSQL image, whose data directory belongs to the `postgres` user:

```bash
docker run --rm -v owned:/var/lib/postgresql/data --entrypoint ls postgres:17 -ld /var/lib/postgresql/data
docker volume rm owned
```

```text
drwxrwxrwt 2 postgres postgres 4096 ... /var/lib/postgresql/data
```

The owner shown is `postgres` (illustrative; the exact mode and times depend on the image), copied from the image into the empty volume, not `root`. A bind mount of an empty host directory in the same place would show the host's owner instead.

### 7.8 What prune would delete

```bash
docker volume ls -f dangling=true
docker volume prune          # prompts; read the list before answering
```

Read the list; answer `n` if you are not sure. In recent Docker versions this removes only anonymous volumes, and `docker volume prune -a` would also remove unused named volumes, including a stopped database's data.

**Common errors.**

- `initdb: error: directory "/var/lib/postgresql/data" exists but is not empty`: the volume holds data from another source (or a mount at the wrong level for this image version). Use a fresh volume or the documented mount point.
- `FATAL: database files are incompatible with server`: the data was created by a different PostgreSQL major version. Dump and restore, or run the matching version.
- `Error response from daemon: invalid mount config for type "bind": bind source path does not exist`: create the host path first.
- `docker: Error response from daemon: ... is not a valid Windows path` on Windows: use WSL2 paths or Docker Desktop's file sharing rules; the labs assume Linux paths.
- `tar: ...: Cannot open: Permission denied` on restore: you ran the restore container as a non-root user; run it as root so that ownership is preserved.

## 8. Hands-on lab

**C12-LAB12: Persist, back up and restore the Brewbase database** (tier: local-containers, free, about 60 minutes). Full instructions: `labs/LAB12_Persist_Back_Up_And_Restore_The_Brewbase_Database/README.md`.

Summary: you run PostgreSQL 17.2 with a named volume and 25 seeded rows, replace the container with `postgres:17` on the same volume, stop the database and back up the volume with a throwaway `alpine` container and `tar`, delete the volume, restore it, and verify the row count is 25 each time. In part B you bind-mount a host configuration directory read-only into a container that runs as user 10001, meet `Permission denied`, and fix it on the host without `chmod 777` and without running as root.

Quick start (Linux with Docker):

```bash
cd labs/LAB12_Persist_Back_Up_And_Restore_The_Brewbase_Database
bash setup.sh        # prepares ~/c12-lab12; nothing runs yet
# ... do the lab by hand, following README.md ...
bash check.sh        # PASS/FAIL lines for the final state
```

`bash solution.sh` performs the whole lab (use it after your own attempt) and `bash cleanup.sh` removes the container, the volume and the folder.

**Honest status.** The scripts passed `bash -n` on a machine without Docker; the `docker` commands in them have not yet been executed. Report any adjustment (for example an unavailable image tag) so that the lab can be corrected.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| Database empty after replacing the container | No volume (data was in the writable layer, or in an anonymous volume that you did not reattach) | `docker inspect <old> --format '{{json .Mounts}}'` before removing; always name the volume |
| Changed `POSTGRES_PASSWORD` but the old password works | The variable is only used when the data directory is empty | Change the password with SQL (`ALTER USER`), or use a new volume for a new database |
| Seed script did not run | The data directory was not empty | Init scripts run only on first start with an empty directory |
| `Permission denied` on a bind-mounted file | uid/gid of the process is not allowed by the host file's owner and mode | `ls -ln`, `id`, `docker inspect ... .Config.User`; adjust modes, or `--user` in development |
| `Read-only file system` | Mount is `:ro` / `readonly` | Correct for config; if the app must write, give it a writable location (a volume or tmpfs) |
| Bind mount shows an empty directory in the container | The host path is wrong (with `-v`, Docker created a fresh empty directory) or hides image content | Use `--mount`; check the path; remember the mount hides the image's files |
| `Permission denied` on RHEL/Rocky although modes are right | SELinux label | Add `:z` or `:Z` to the bind mount |
| Disk full from `/var/lib/docker/volumes` | Orphaned anonymous volumes | `docker system df -v`, `docker volume ls -f dangling=true`; remove deliberately |
| `docker volume prune -a` removed a database | The database container had been removed, so the volume was "unused" | Back up before cleaning; never run prune with `-a` blindly |
| Restore produced an empty or broken database | Archive made while the database was running, or of the wrong path | Stop the database (or use `pg_dump`); check `tar tzf` shows `PG_VERSION` at the top |
| Files on a bind mount owned by root on the host | The container process ran as root and created them | Run as a non-root user; fix ownership with `chown`; do not `sudo` around it |

## 10. Best practices

- Decide for every path whether it is disposable (layer or tmpfs), owned by the application (named volume) or supplied by the host (bind mount). Write the decision in the Compose file or Dockerfile comments.
- Name your volumes; never rely on anonymous ones for anything that matters.
- Mount configuration read-only. Make mounts read-only by default and writable by exception.
- Use `--mount` (or Compose long syntax) in scripts and reviews; use `-v` only for quick interactive work.
- Create and `chown` application data directories in the image at build time, and run the application as a fixed non-root user; avoid `chown -R` at every start.
- Back up volumes with a procedure that is consistent (stopped database or `pg_dump`), stored off the host, and **restored regularly**.
- Never put secrets in images or world-readable bind mounts; use secrets mechanisms or tmpfs.
- Treat `docker volume prune`, `docker system prune --volumes` and `down -v` as destructive commands: read before you confirm, and keep them out of production runbooks.
- Record the image tag you run the database with, and plan major-version upgrades as dump-and-restore (or `pg_upgrade`) exercises, never as a tag change.

## 11. Knowledge check

Answers are in `exercises/L12_answers.md`.

1. **(Multiple choice)** You run `docker rm -f db` for a PostgreSQL container started with `-v pgdata:/var/lib/postgresql/data`. What happens to the data?
   a) it is deleted with the container  b) it stays in the volume `pgdata`  c) it moves to the writable layer of the image  d) it is copied to the host's home directory

2. **(Multiple choice)** A new PostgreSQL container starts on an existing, non-empty data volume, with an init script in `/docker-entrypoint-initdb.d`. What happens to the script?
   a) it runs again and may duplicate data  b) it runs only if `POSTGRES_PASSWORD` changed  c) it is skipped, because initialisation only happens on an empty data directory  d) it runs in read-only mode

3. **(Conceptual)** Compare `-v "$PWD/config:/config:ro"` and `--mount type=bind,source="$PWD/config",target=/config,readonly`. Give one situation where the two behave differently and say which behaviour you prefer.

4. **(Scenario)** The application runs as uid 10001. Its configuration directory on the host is owned by uid 1000, mode `700`, and mounted read-only. The application cannot read it. Give two correct fixes and one fix you would reject, with reasons.

5. **(Calculation)** You create a tmpfs mount with `tmpfs-size=134217728`. How many mebibytes is that? A container writes 150 MiB of temporary files into it. What happens?

6. **(Scenario)** A colleague says: "A volume that nobody uses is junk; just run `docker volume prune -a` every night." Explain what "unused" means to Docker, why this is dangerous for a database whose container is stopped, and what you would do instead.

7. **(Practical)** Write the two commands that back up the named volume `pgdata` to `./backup/pgdata.tgz` using an `alpine` container, with the volume mounted read-only, and then restore it into a new empty volume of the same name. State one condition under which the backup of a PostgreSQL volume is unsafe.

8. **(Predict the output)** The host directory `~/cfg` contains `app.conf` (mode 644, directory mode 755). You run `docker run --rm -v ~/cfg:/config:ro alpine sh -c 'echo x >> /config/app.conf'`. What does the command print and why?

9. **(Conceptual)** On a Rocky Linux host with SELinux enforcing, a bind mount fails with `Permission denied` although `ls -l` shows generous modes. What is the probable cause, what flag do you add, and what is the difference between the two possible flags?

10. **(Conceptual)** After upgrading the image tag from `postgres:17` to a hypothetical `postgres:18` on the same volume, the container exits with an error about incompatible data. Explain why this is expected and how a major upgrade should be done.

## 12. Practical assignment

**Scenario.** The Brewbase staging database is run with an anonymous volume and nobody has ever restored a backup. You must show that data survives a container replacement, that a backup can be restored, and that the config mount works for a non-root service.

**Requirements.** Complete **C12-LAB12** and:

1. Show the three row counts (original, after replacing `postgres:17.2` with `postgres:17`, after restore) in `~/c12-lab12/evidence.txt`; all three must be 25.
2. The backup archive `~/c12-lab12/backup/pgdata.tgz` exists and contains `PG_VERSION`; the volume was removed before the restore (show `docker volume ls` before and after in the evidence file).
3. The database container uses a **named** volume (`docker inspect --format '{{json .Mounts}}'` in the evidence file shows `"Type":"volume"` and the name).
4. The configuration is readable by uid 10001 through a read-only bind mount; a write attempt fails with `Read-only file system`. You did not use `chmod 777`, run the container as root, or run `--privileged`.
5. Add a paragraph (80 to 150 words) answering: "Which three commands in this lab could have destroyed the data, and what protected it in each case?"
6. `bash check.sh` prints PASS for every check.

Acceptance: all `check.sh` checks pass, the evidence file contains the outputs asked for, and the paragraph names at least `docker rm -f`, `docker volume rm` and a prune or `down -v` style command with a reason each was safe or unsafe. Hints: `exercises/L12_hints.md`. Reference solution: `exercises/L12_solution.md`.

## 13. Lesson summary

- A container's writable layer dies with the container. Anything you must keep goes in a mount.
- Named volumes are managed by Docker, survive `docker rm`, start with the image's content and ownership, and suit databases. Bind mounts expose host paths, hide image content and keep host ownership; they suit configuration (read-only) and development source. tmpfs lives in memory only.
- Prefer `--mount` for clarity and safety; use `:ro` / `readonly` by default for configuration.
- The PostgreSQL image initialises only an empty data directory; environment variables and init scripts then do nothing. Patch upgrades reuse the data; major upgrades need dump-and-restore or `pg_upgrade`.
- Back up a volume with a throwaway container and `tar` (stop the database first) or with `pg_dump`; test the restore.
- Permission problems are numeric uid/gid mismatches: fix host modes, use `--user` in development, `chown` at build time, and avoid `777`. On SELinux hosts add `:z` or `:Z`.
- Prune commands delete state: "unused" means "not referenced by any container", which includes a database container you stopped and removed.

**Next:** C12-L13 puts all seven Brewbase services, their networks and their volumes into one Compose file.

## 14. Further learning

All optional.

- **Docker documentation** (Docker Inc.): the storage section (volumes, bind mounts, tmpfs) and the official `postgres` image page, whose "Where to store data" notes describe the data directory for each version. https://docs.docker.com/
- **Docker: Get started guides and workshop** (Docker Inc.): the persistence part of the workshop practises volumes and bind mounts with a small application. https://docs.docker.com/get-started/
