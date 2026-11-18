---
id: C15-L20
course: C15
module: C15-M6
title: Authentication, ServiceAccounts and RBAC
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L03]
environment: local-k8s
cost: "Free. kind on Docker Engine; no accounts and no paid services."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "kubectl v1.37.x", "openssl", "Bash on Ubuntu 24.04"]
diagrams: [C15-D15]
labs: [C15-LAB20]
deprecations: [DEP-48]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Authentication, ServiceAccounts and RBAC

## 1. Lesson introduction

Brewbase now runs on a shared Kubernetes cluster. Dana, a developer, needs to read logs and restart `orders-api` in the development namespace. Omar, who is on call, needs to do more in production-like namespaces. The CI pipeline must deploy new images but must never read database passwords. An auditor needs to look at everything and change nothing. Today all four use the same admin kubeconfig that came with the cluster, which means every one of them can delete the whole cluster, read every Secret and impersonate anybody else.

Kubernetes has a precise answer to "who is this and what may they do", and it is split into three separate decisions that the API server makes for every single request: **authentication** (who are you), **authorization** (may you do this) and **admission** (is this particular object acceptable). This lesson teaches the first two in depth and shows where the third fits; lessons C15-L21 and C15-L22 build on it.

You will learn how people and programs are identified, why Kubernetes has no "user" object, how ServiceAccount tokens work now that long-lived token Secrets are gone, how to write **Roles, ClusterRoles and bindings** that grant exactly what is needed, how to prove a permission boundary with `kubectl auth can-i`, and which permissions are quietly equivalent to cluster-admin.

**The problem this lesson solves:** a shared admin credential makes every mistake and every compromise cluster-wide. Least-privilege identities, verified with real checks, shrink the damage of both.

## 2. Prerequisites

- C15-L03: you can use `kubectl` against a kind cluster, read a kubeconfig (clusters, users, contexts) and know that every action is a REST request to the API server.
- From C04 and C12: HTTPS, certificates and a certificate authority (CA) as a trust anchor; what a container is.
- A kind cluster, or the lab script will create one.

**Self-check:**

1. What does the API server do with a request before it reaches etcd? (It authenticates, authorizes and runs admission, then validates and stores the object.)
2. What is in a kubeconfig `user` entry? (Credentials: a client certificate and key, a token, or an exec plugin.)
3. What is the difference between a namespaced and a cluster-scoped resource? (A Pod lives in a namespace; a Node or a Namespace does not.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how the API server authenticates users (client certificates, OIDC) and workloads (ServiceAccount tokens).
2. Grant least-privilege access with Roles, ClusterRoles, RoleBindings and ClusterRoleBindings, including aggregated roles.
3. Verify permissions with `kubectl auth can-i --as` and `kubectl auth whoami`.
4. Issue short-lived ServiceAccount tokens with `kubectl create token` and disable token automounting where it is not needed.

## 4. Conceptual explanation

### 4.1 Three questions, asked in order

Every request to the API server, whether from `kubectl`, a controller, the kubelet or a Pod, passes through the same chain:

| Stage | Question | Typical failure | HTTP status |
|---|---|---|---|
| Authentication (authn) | Who is the caller? | Expired certificate, bad token | 401 Unauthorized |
| Authorization (authz) | Is this caller allowed this verb on this resource? | Missing Role or binding | 403 Forbidden |
| Admission | Is this object acceptable, and should it be changed? | Policy rejection, webhook error | 400, 403 or 422 with a message naming the policy |

The order matters when you debug. A `403` from RBAC says nothing about whether the object is valid, and an admission rejection means authorization already succeeded. Knowing which gate said no tells you which team and which file to look at.

### 4.2 Users are not objects

Run `kubectl get users` and you get an error: there is no `User` resource. Kubernetes does not store human accounts. It **trusts an external system to vouch for them** and reads the identity out of the credential. The identity is a **username** and a list of **groups**, both plain strings. Common sources:

- **Client certificates.** The API server trusts a CA (`--client-ca-file`). A certificate signed by that CA is accepted, the certificate's **Common Name (CN)** becomes the username and each **Organization (O)** entry becomes a group. A certificate with `CN=dana, O=brewbase-devs` is user `dana` in group `brewbase-devs`. kubeadm and kind admin kubeconfigs work this way. The weakness: Kubernetes cannot revoke one certificate, so keep them short-lived and use them for bootstrap, break-glass access and small labs, not for a large team.
- **OpenID Connect (OIDC).** The API server is configured with an issuer URL and client ID; the user obtains an ID token from the identity provider (Keycloak, Entra ID, Okta, Google) and presents it as a bearer token. Claims map to username and groups. This is the normal choice for people because off-boarding someone in the identity provider stops new tokens at once. A kubeconfig `exec` plugin such as `kubelogin` fetches and refreshes the token.
- **Cloud IAM mappings.** Managed services (EKS, AKS, GKE) authenticate you with a cloud identity and map it to a Kubernetes username or group. The mechanism differs per cloud (compared in C17-C19); the RBAC half of the story is identical everywhere.
- **Webhook token authentication and authenticating proxies** also exist and appear in enterprise setups.

The practical consequence: **creating a person in Kubernetes means creating a credential the API server will accept, and then writing RBAC for the name inside it.** The lab does this with certificates signed through the CertificateSigningRequest API.

### 4.3 ServiceAccounts: identities for programs

A **ServiceAccount** is the one identity type Kubernetes does store. It is a namespaced object that Pods use to authenticate to the API server, for example a controller that lists Pods or a CI job that applies manifests. Its username is `system:serviceaccount:<namespace>:<name>`, and it belongs to the groups `system:serviceaccounts` and `system:serviceaccounts:<namespace>`.

Every namespace gets a `default` ServiceAccount, and every Pod that names none runs as it. The `default` account has no permissions beyond what every authenticated caller gets (basic discovery), so the right habit is: create one ServiceAccount per workload that needs API access, bind only what it needs, and leave everything else on `default`.

### 4.4 Tokens: bound, projected and expiring

A Pod proves it is a given ServiceAccount with a **JSON Web Token (JWT)** signed by the API server. The history matters because older tutorials still show it:

- **Before v1.24**, creating a ServiceAccount automatically created a Secret of type `kubernetes.io/service-account-token` holding a token that never expired. A leaked copy was a permanent credential.
- **Since v1.24**, that Secret is **no longer auto-created** (what changed: DEP-48). Guides that run `kubectl get secret $(kubectl get sa x -o jsonpath=...)` return nothing on a current cluster. Pods instead get a **projected volume** token: the kubelet asks the API server for it through the **TokenRequest API**. The token is **bound** to the Pod (it stops working when the Pod is deleted), has an **audience** (which service may accept it) and an **expiry** (about one hour by default), and the kubelet renews it before it expires. The Pod finds it at `/var/run/secrets/kubernetes.io/serviceaccount/token`, next to the cluster CA certificate and the namespace name.
- You can still create a legacy token Secret by hand (`type: kubernetes.io/service-account-token` plus the annotation `kubernetes.io/service-account.name`). It works and never expires. Treat it as a last resort for old software that cannot do better.

For a script outside the cluster that needs a ServiceAccount credential, ask for a short-lived token:

```bash
kubectl create token ci-deployer -n brewbase-ci --duration=15m
```

This calls the TokenRequest API and prints a JWT that expires in 15 minutes. Its audience defaults to the API server, so it works against the API but not against other services that check audiences.

**Not every Pod needs a token.** A web server that never talks to the API gets a credential it will never use, and an attacker with code execution in that Pod gets it too. Turn automounting off:

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: web
automountServiceAccountToken: false
```

or per Pod with `spec.automountServiceAccountToken: false`. The Pod-level setting wins when both are set. Make this your default for workloads that do not call the API.

### 4.5 RBAC: roles are lists of allowed actions

**Role-based access control (RBAC)** is the standard authorizer (`--authorization-mode=Node,RBAC`; the `Node` authorizer is a special case for kubelets). It has four object kinds and one rule: **permissions are only ever added; there is no deny.** If no rule allows a request, it is forbidden.

| Object | Scope | Purpose |
|---|---|---|
| `Role` | One namespace | A set of allowed (resource, verb) pairs inside that namespace |
| `ClusterRole` | Cluster | The same, for cluster-scoped resources (nodes, namespaces, CRDs), for non-resource URLs such as `/healthz`, or as a reusable template |
| `RoleBinding` | One namespace | Grants a Role or a ClusterRole to subjects **in that namespace only** |
| `ClusterRoleBinding` | Cluster | Grants a ClusterRole to subjects in **every** namespace and for cluster-scoped resources |

A rule has four parts: `apiGroups`, `resources`, `verbs` and optionally `resourceNames`.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: orders-operator
  namespace: brewbase-dev
rules:
  - apiGroups: [""]                 # "" is the core group (pods, services, secrets...)
    resources: ["pods", "pods/log"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch", "patch"]
  - apiGroups: ["apps"]
    resources: ["deployments/scale"]
    resourceNames: ["orders-api"]
    verbs: ["update", "patch"]
```

Points that cause real bugs:

- **`apiGroups`** must match the resource: pods are in `""`, Deployments in `apps`, Ingress in `networking.k8s.io`, Jobs in `batch`. `kubectl api-resources -o wide` lists group, name and verbs for everything the cluster serves.
- **Verbs** map to HTTP: `get`, `list`, `watch` (read), `create`, `update`, `patch`, `delete`, `deletecollection`, plus special verbs `bind`, `escalate`, `impersonate`. `list` returns every object including their full content, so `list` on Secrets reveals every Secret value, not just names.
- **Subresources** are separate resources: `pods/log` (reading logs), `pods/exec` (running commands inside a container), `pods/portforward`, `deployments/scale`, `nodes/proxy`. Granting `pods` does not grant `pods/log`; granting `pods/exec` lets someone run commands in Pods, which is a data-access permission, not a read-only one.
- **`resourceNames`** restricts a rule to named objects. It cannot restrict `list`, `watch` or `create` (the name is not known at request time), so use it for `get`, `update`, `patch` and `delete`.
- A subject can have many bindings; the effective permission is the **union** of all of them.

### 4.6 Bindings, and reusing a ClusterRole inside a namespace

A binding connects a role to **subjects**: `User`, `Group` or `ServiceAccount`. A very useful pattern is to define a ClusterRole once and bind it with RoleBindings in each namespace where it should apply:

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: dana-edits
  namespace: brewbase-dev
subjects:
  - kind: User
    name: dana
    apiGroup: rbac.authorization.k8s.io
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: edit
```

Dana now has the `edit` role **in `brewbase-dev` only**, even though `edit` is a ClusterRole. The binding scope decides the reach. Note that `roleRef` is immutable: to change what a binding points at, delete and recreate it.

Kubernetes ships user-facing ClusterRoles you should reuse before writing your own:

| ClusterRole | What it grants (summary) |
|---|---|
| `view` | Read most namespaced objects; **not** Secrets, and not Roles or RoleBindings |
| `edit` | Read and write most namespaced objects including Secrets and Pods exec; not Roles or RoleBindings |
| `admin` | `edit` plus Roles and RoleBindings inside the namespace (when bound with a RoleBinding) |
| `cluster-admin` | Everything, everywhere (when bound with a ClusterRoleBinding), including the ability to write any RBAC |

Notice what `edit` includes: reading Secrets. Many teams discover that "developers can edit" means "developers can read production database passwords". If that is not acceptable, write a narrower Role as in the example above.

### 4.7 Aggregated ClusterRoles

When you install a CustomResourceDefinition (CRD), for example Prometheus's `ServiceMonitor`, the built-in `view` and `edit` roles know nothing about it, so Dana cannot read the new objects. Kubernetes solves this with **aggregation**: a ClusterRole with an `aggregationRule` has its `rules` filled in automatically from every ClusterRole that carries a matching label.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: brewbase-auditor
aggregationRule:
  clusterRoleSelectors:
    - matchLabels:
        brewbase.dev/aggregate-to-auditor: "true"
rules: []                      # filled in by the controller; do not edit
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: brewbase-auditor-recipes
  labels:
    brewbase.dev/aggregate-to-auditor: "true"
rules:
  - apiGroups: ["brewbase.dev"]
    resources: ["brewrecipes"]
    verbs: ["get", "list", "watch"]
```

The built-in `view`, `edit` and `admin` use exactly this mechanism with labels such as `rbac.authorization.k8s.io/aggregate-to-view: "true"`. A CRD author ships a small ClusterRole with that label and `view` automatically learns about the new kind. Aggregation is also a convenient way to build your own "auditor" role from reusable parts, which is what the lab does.

### 4.8 Asking "may they?" with `kubectl auth`

You should never grant access and hope. Kubernetes answers permission questions directly:

```bash
kubectl auth can-i delete pods -n brewbase-dev --as dana --as-group brewbase-devs
kubectl auth can-i --list -n brewbase-dev --as dana --as-group brewbase-devs
kubectl auth can-i get secrets -n brewbase-dev --as system:serviceaccount:brewbase-ci:ci-deployer
kubectl auth whoami
```

`--as` makes `kubectl` **impersonate** that identity for the check; your own credential must be allowed to impersonate (cluster-admin is). `--as-group` supplies the groups, which matters because bindings often name groups and `--as` alone does not add them. `can-i` prints `yes` or `no` (and exits with 0 or 1, which makes it usable in scripts). `--list` prints everything the identity may do in a namespace. `kubectl auth whoami` (stable since v1.28) shows the username, groups and extra attributes the API server derived from **your own** credential, the quickest way to see what a kubeconfig really is.

`can-i` evaluates RBAC only. It does not know about admission policies, so "yes" does not guarantee a request succeeds, and it does not exercise the real credential. In the lab you also make **real requests** with Dana's own certificate to catch mistakes such as a wrong group in the certificate.

### 4.9 Dangerous permissions

Some permissions look small and are not. Review any role that contains these as if it were cluster-admin:

| Permission | Why it is dangerous |
|---|---|
| `secrets` with `get`, `list` or `watch` | Reads every password and token in scope; `list` returns values |
| `pods/exec`, `pods/attach`, `pods/portforward` | Runs commands inside workloads and reaches their credentials and data |
| `pods` `create` (without admission limits) | Can mount any Secret, run as any ServiceAccount in the namespace and, without Pod Security, run privileged |
| `serviceaccounts/token` `create` | Mints tokens for any ServiceAccount it can name |
| `impersonate` on users, groups or ServiceAccounts | Acts as anyone, including `system:masters` |
| `escalate`, `bind` on roles | Can write or bind roles that carry more rights than the caller has |
| `roles`/`clusterroles` `create` or `update` | Prevented from granting more than you hold unless you also have `escalate`; know the rule |
| `nodes/proxy` | Reaches the kubelet API and so every Pod on the node, historically with weak auditing |
| `*` verbs or resources | Everything, including resources added later |

Kubernetes blocks simple privilege escalation: you cannot create a Role containing permissions you lack unless you hold `escalate`, and you cannot bind a role unless you hold its permissions or `bind`. Those two verbs exist to be handed out rarely.

### 4.10 A least-privilege CI deployer

The CI pipeline (built in C11-L19) needs to apply Deployments, Services and ConfigMaps in two namespaces. It does not need to read Secrets, touch other namespaces, create RBAC objects or exec into Pods. The design:

1. A ServiceAccount `ci-deployer` in its own namespace `brewbase-ci` (so the namespaces it deploys to contain no deployer credential).
2. A ClusterRole `brewbase-deployer` listing exactly the verbs and resources CI applies.
3. **RoleBindings** (not a ClusterRoleBinding) in `brewbase-dev` and `brewbase-staging` that bind the ClusterRole to that ServiceAccount.
4. The pipeline fetches a token with `kubectl create token ci-deployer -n brewbase-ci --duration=10m` at the start of each run (or, better, uses workload identity federation so it never holds a Kubernetes token at all).

Because `kubectl apply` needs `get`, `list`, `patch` and `create` on what it manages, and `kubectl rollout status` needs `get` and `watch` on Deployments, build the role by running the real pipeline step with `--as` and fixing each `Forbidden` message until it passes. Then remove anything you added "just in case".

## 5. Architecture and working principles

### 5.1 The journey of one request

```mermaid
%% C15-D15 API request authentication authorization admission
%% Used in: C15-L20. Alt text: A sequence diagram of one API request. The client sends a request to the API server, which authenticates it with certificates, tokens or OIDC, authorizes it with the Node and RBAC authorizers, runs mutating admission, validates the schema, runs validating admission and policies, and only then writes to etcd and returns a response; failures at each stage return 401, 403 or an admission error.
sequenceDiagram
    autonumber
    participant C as Client (kubectl, Pod, CI)
    participant A as kube-apiserver
    participant N as Authenticators (cert, OIDC, SA token)
    participant Z as Authorizers (Node, RBAC)
    participant M as Admission (mutating, then validating)
    participant E as etcd
    C->>A: HTTPS request (verb, resource, credential)
    A->>N: Who is this?
    N-->>A: username + groups (or 401 Unauthorized)
    A->>Z: May username do verb on resource in namespace?
    Z-->>A: allowed (or 403 Forbidden)
    A->>M: Mutating webhooks and policies may change the object
    M-->>A: modified object
    A->>A: Validate object against the schema
    A->>M: Validating policies and webhooks
    M-->>A: accept (or rejection message)
    A->>E: Persist the object
    E-->>A: stored
    A-->>C: 2xx response
```

*Figure 1. The three gates every API request passes before it is stored.*

How to read it:

1. The client opens a TLS connection and sends the request with its credential: a client certificate in the handshake, or an `Authorization: Bearer` header.
2. The API server offers the credential to each configured authenticator in turn; the first that recognises it wins. The result is a username and groups, or the request ends with `401`.
3. The authorizers run next, in order (for example `Node`, then `RBAC`). Any one that allows the request is enough; if none does, the answer is `403`.
4. Mutating admission (webhooks and, since v1.36, MutatingAdmissionPolicy) may rewrite the object, for example injecting defaults.
5. The object is validated against its schema, then **validating** admission runs (Pod Security Admission, ValidatingAdmissionPolicy, webhooks). One rejection stops the request.
6. Only then is the object written to etcd. Controllers react to the stored change; they authenticate as ServiceAccounts or as system users and go through the same gates.

**Alt text:** a sequence diagram showing authentication, authorization, mutating admission, schema validation, validating admission and the etcd write, with the failure status each stage returns.

### 5.2 How RBAC decides

For each request the RBAC authorizer collects every RoleBinding in the request's namespace and every ClusterRoleBinding, keeps those whose subjects match the username, a group of the user or the ServiceAccount, loads the referenced roles and checks whether any rule covers the request's API group, resource (and subresource), verb and, if present, resource name. One matching rule is enough. The rules are held in memory by the API server, so changes apply within a moment, with no restart.

Three consequences are worth memorising:

- **No deny and no ordering.** You cannot write "everyone except Dana". Group your subjects so that the right people are in the right groups.
- **Bindings are the grant.** A Role that nobody is bound to does nothing; a ClusterRoleBinding to `system:authenticated` hands the role to every logged-in identity.
- **Scope comes from the binding, not from the role.** A ClusterRole bound by a RoleBinding is namespaced.

### 5.3 Service account token flow inside a Pod

When the kubelet starts a Pod that mounts a ServiceAccount token, it requests a token from the API server (TokenRequest) bound to that Pod object and its UID, with a requested lifetime and audience. It writes the token to a projected volume file and rewrites the file with a new token before the old one expires, so a well-written client must **re-read the file** rather than cache the string forever. Official client libraries do this. The cluster CA bundle and namespace name are projected next to it. The API server validates the signature and checks that the bound Pod still exists, which is why a token copied from a deleted Pod stops working.

## 6. Real-world engineering examples

1. **The over-generous developer role.** A platform team binds every developer to `edit` on all namespaces so nobody is blocked. During a security review they find 40 people can read the production database Secret. The fix is a custom role that grants workload read/write and `pods/log` but not `secrets`, with Secret access limited by `resourceNames` to the few items a developer truly needs, and `edit` kept only for the on-call group.
2. **The long-lived pipeline token.** A pipeline stores a ServiceAccount token Secret created years ago in a CI variable. It is valid forever and is exposed in build logs once. After the incident the team switches to `kubectl create token --duration=10m` at the start of each pipeline run, and RoleBindings scoped to two namespaces, so a leaked token expires in minutes and reaches little.
3. **The controller that nobody audited.** A third-party operator is installed with a ClusterRole that allows `*` on `*`. Because RBAC has no deny, nothing can narrow it except rewriting the role. Reviewing vendor manifests, and searching for roles with `kubectl get clusterroles -o json | jq` for wildcards, is part of installing any operator.
4. **The auditor.** Finance wants to see what is running. Instead of giving them `cluster-admin` or screenshots, an aggregated read-only ClusterRole bound to their identity-provider group lets them `get`, `list` and `watch` workloads and custom resources, and nothing else; each new CRD adds a label-carrying role and the auditor sees it without any change to the binding.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

All commands are for Linux (Ubuntu 24.04) with a kind cluster and an admin kubeconfig. The outputs shown are typical; names and timings will differ.

### 7.1 Who am I?

```bash
kubectl auth whoami
```

```text
ATTRIBUTE   VALUE
Username    kubernetes-admin
Groups      [kubeadm:cluster-admins system:authenticated]
```

The exact group names depend on the version that created the cluster. This confirms that the admin kubeconfig is a certificate identity, not a special object.

### 7.2 A user from a certificate

The kubeadm and kind CA signs certificates through the CertificateSigningRequest (CSR) API, so you do not need the CA key:

```bash
openssl genrsa -out dana.key 2048
openssl req -new -key dana.key -subj "/CN=dana/O=brewbase-devs" -out dana.csr
cat <<EOF | kubectl apply -f -
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: dana
spec:
  request: $(base64 -w0 < dana.csr)
  signerName: kubernetes.io/kube-apiserver-client
  expirationSeconds: 86400
  usages: ["client auth"]
EOF
kubectl certificate approve dana
kubectl get csr dana -o jsonpath='{.status.certificate}' | base64 -d > dana.crt
```

Flags worth understanding: the `-subj` string sets CN (user) and O (group); `signerName: kubernetes.io/kube-apiserver-client` asks for a certificate that the API server will accept for client authentication; `expirationSeconds: 86400` requests a one-day certificate (the minimum allowed is 600 seconds). Approval is itself an RBAC-protected action (`certificatesigningrequests/approval`), which is how an organisation can let a security team issue identities without cluster-admin.

Build a kubeconfig for Dana without touching your own:

```bash
kubectl config set-credentials dana --client-certificate=dana.crt --client-key=dana.key --embed-certs=true --kubeconfig=dana.kubeconfig
kubectl config set-cluster kind --server="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')" \
  --certificate-authority=<(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d) \
  --embed-certs=true --kubeconfig=dana.kubeconfig
kubectl config set-context dana@kind --cluster=kind --user=dana --kubeconfig=dana.kubeconfig
kubectl config use-context dana@kind --kubeconfig=dana.kubeconfig
KUBECONFIG=dana.kubeconfig kubectl auth whoami
```

```text
ATTRIBUTE   VALUE
Username    dana
Groups      [brewbase-devs system:authenticated]
```

At this moment Dana is **authenticated and powerless**:

```bash
KUBECONFIG=dana.kubeconfig kubectl get pods -n brewbase-dev
```

```text
Error from server (Forbidden): pods is forbidden: User "dana" cannot list resource "pods" in API group "" in the namespace "brewbase-dev"
```

That single line contains everything RBAC checked: the **user**, the **verb** (`list`), the **resource** and its **API group**, and the **namespace**. Reading it correctly is half of RBAC debugging.

### 7.3 Grant, then prove

```bash
kubectl create role orders-operator -n brewbase-dev \
  --verb=get,list,watch --resource=pods,pods/log,deployments.apps
kubectl create rolebinding dana-orders-operator -n brewbase-dev \
  --role=orders-operator --group=brewbase-devs
kubectl auth can-i list pods -n brewbase-dev --as dana --as-group brewbase-devs
kubectl auth can-i delete pods -n brewbase-dev --as dana --as-group brewbase-devs
kubectl auth can-i list pods -n brewbase-staging --as dana --as-group brewbase-devs
```

```text
yes
no
no
```

The binding names the **group** `brewbase-devs`, so every certificate with that Organization gets the permission. The third answer is `no` because a RoleBinding reaches only its own namespace.

### 7.4 A ServiceAccount token and an automount switch

```bash
kubectl create namespace brewbase-ci
kubectl create serviceaccount ci-deployer -n brewbase-ci
TOKEN=$(kubectl create token ci-deployer -n brewbase-ci --duration=10m)
echo "$TOKEN" | cut -d. -f2 | base64 -d 2>/dev/null | head -c 300; echo
```

The middle segment of a JWT is its claims in base64. You should see `exp` (expiry), `aud` (audience, the API server) and `sub` (`system:serviceaccount:brewbase-ci:ci-deployer`). To test with the token as a credential, pass `--token="$TOKEN"` to `kubectl`; with no RoleBinding yet it will be forbidden everywhere, which proves least privilege is the default.

To see what a Pod receives, run a throwaway Pod and list the projected directory:

```bash
kubectl run tokencheck --rm -it --restart=Never --image=docker.io/library/busybox:1.36 -n brewbase-ci -- ls /var/run/secrets/kubernetes.io/serviceaccount
```

```text
ca.crt     namespace  token
```

Repeat with `--overrides='{"spec":{"automountServiceAccountToken":false}}'` and the directory does not exist.

## 8. Hands-on lab

**Lab C15-LAB20, Team access for Brewbase** (tier `local-k8s`, free, about 60 to 75 minutes). Folder: `labs/LAB20_Team_Access_For_Brewbase/`.

The setup script creates a kind cluster with two Brewbase namespaces (`brewbase-dev`, `brewbase-staging`), a stand-in `orders-api` Deployment, a Secret and a small custom resource definition. You then:

1. Create client-certificate identities for Dana (developer, group `brewbase-devs`) and Omar (on call, group `brewbase-oncall`) through the CSR API and build a kubeconfig for each.
2. Write a least-privilege `brewbase-deployer` ClusterRole and bind it to the `ci-deployer` ServiceAccount with RoleBindings in the two namespaces only.
3. Build the auditor with an aggregated ClusterRole fed by two small ClusterRoles, one of them for the custom resource.
4. Prove every boundary: `check.sh` runs 20 `kubectl auth can-i` assertions and four real requests made with the actual credentials.

`solution.sh` performs the reference solution. In the browser version of this course the **SIM-K8S** simulation (coming on the website) will let you write RBAC rules and ask "can this identity do this?" without a cluster. Run `bash check.sh` any time; it prints `PASS` or `FAIL` for each assertion.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Forbidden ... cannot list resource "pods/log"` although Pods are readable | Subresource not granted | Add `pods/log` to `resources` |
| `can-i` says yes with `--as dana`, but Dana's real request is forbidden | Binding names a group; `--as` without `--as-group` gave no group, or the certificate has no `O=` | Use `--as-group`; check the certificate with `openssl x509 -noout -subject -in dana.crt` and `kubectl auth whoami` with Dana's kubeconfig |
| `can-i` says no for a ServiceAccount | Wrong username format | Use `--as system:serviceaccount:<namespace>:<name>` |
| RoleBinding created, still forbidden in another namespace | RoleBinding is namespaced | Create a RoleBinding in each namespace, or a ClusterRoleBinding if cluster-wide access is truly intended |
| `error: roleRef ... cannot be changed` | `roleRef` is immutable | Delete and recreate the binding |
| `escalation: user ... is attempting to grant RBAC permissions not currently held` | You tried to create a role with permissions you lack | Ask someone who holds them, or hold `escalate`; this is working as intended |
| Aggregated role has empty `rules` | Label mismatch with `clusterRoleSelectors` | Compare `kubectl get clusterrole -l <label>` and the label key and value exactly |
| `Unauthorized` (401) not `Forbidden` | Certificate expired or signed by another CA, bad token, token of a deleted Pod | Check `kubectl config view`, certificate dates (`openssl x509 -enddate`), re-issue |
| Old guide says "get the SA token secret" and it is empty | Token Secrets are no longer auto-created | `kubectl create token NAME` |
| `kubectl create token` rejected with a duration error | Duration shorter than 10 minutes or longer than the server maximum | Use a value between `10m` and the allowed maximum |
| Pod has no `/var/run/secrets/...` | `automountServiceAccountToken: false` | Intended for Pods that never call the API; enable only where needed |

## 10. Best practices

- **One ServiceAccount per workload that needs the API; none for workloads that do not** (`automountServiceAccountToken: false`).
- **Prefer short-lived credentials**: `kubectl create token --duration`, OIDC, and certificates with `expirationSeconds` of a day or less for humans.
- **Bind groups, not individuals**, and manage membership in the identity provider.
- **Prefer RoleBindings to ClusterRoleBindings**, and reuse ClusterRoles as templates.
- **Do not hand out `edit`, `admin` or `cluster-admin` by default.** Write roles from what the person's tools actually call; list `can-i --list` and trim.
- **Review dangerous verbs** (section 4.9) in every role, especially those shipped in operator manifests.
- **Test with real requests** as well as `can-i`, and put the assertions in a script that runs in CI so access cannot drift unnoticed.
- **Keep RBAC in Git** (Helm or Kustomize, C15-L16 to C15-L18) and review changes like code.
- Remember the other two gates: RBAC says who may create a Pod, **admission** (C15-L21) says what that Pod may contain.

## 11. Knowledge check

1. A request returns `401 Unauthorized`. Which stage rejected it? (a) authentication (b) authorization (c) admission (d) etcd.
2. You bind the built-in ClusterRole `edit` to Dana with a RoleBinding in `brewbase-dev`. Where can Dana edit Deployments? (a) all namespaces (b) `brewbase-dev` only (c) nowhere until a ClusterRoleBinding exists (d) cluster-scoped resources only.
3. Explain why a ClusterRole that grants `get, list` on Secrets is more dangerous than the same grant on ConfigMaps, and name two other permissions that are equivalent to reading data you did not intend to expose.
4. What changed in Kubernetes v1.24 about ServiceAccount tokens, and what do you run today to get a credential for a ServiceAccount outside the cluster?
5. A teammate writes a RoleBinding for group `brewbase-devs` and tests with `kubectl auth can-i get pods --as dana`. It says `no`, yet Dana's certificate has `O=brewbase-devs`. Why, and what is the correct test?
6. Scenario: a pipeline needs to run `kubectl apply` and `kubectl rollout status` for Deployments, Services and ConfigMaps in two namespaces and nothing else. Describe the ServiceAccount, role and bindings you would create, and say what you would verify.
7. Practical: write the single `kubectl` command that lists everything the identity `system:serviceaccount:brewbase-ci:ci-deployer` may do in `brewbase-dev`.
8. Why can `can-i` return `yes` while the real request still fails? Give two reasons.
9. Explain aggregated ClusterRoles in two or three sentences and say why they help when you install a new CRD.

Answers are in `exercises/L20_answers.md`.

## 12. Practical assignment

Brewbase adds a third namespace, `brewbase-prod`, and a new group, `brewbase-support`. Using the lab cluster:

1. Create a user `sam` (group `brewbase-support`) by certificate. Sam must be able to read Pods and logs and run `kubectl rollout restart` on Deployments in `brewbase-prod`, and must **not** be able to read Secrets, exec into Pods or touch any other namespace.
2. Create a ServiceAccount `metrics-reader` in `brewbase-prod` that can only `get` and `list` Pods in `brewbase-prod`, with a Pod spec that mounts its token explicitly and a second Pod with the token disabled.
3. Write ten `can-i` assertions (five yes, five no) as a script `assert.sh` that exits non-zero on any wrong answer, and make one **real** request with Sam's own kubeconfig.
4. Explain in five lines which of the four dangerous permissions in section 4.9 you deliberately left out and why.

Acceptance criteria: `assert.sh` passes; Sam's `kubectl get pods -n brewbase-prod` works and `kubectl get secrets -n brewbase-prod` returns `Forbidden`; `kubectl auth can-i --list --as=system:serviceaccount:brewbase-prod:metrics-reader -n brewbase-prod` shows only Pod reads (plus the default discovery entries). Hints: `exercises/L20_hints.md`; reference solution: `exercises/L20_solution.md`.

## 13. Lesson summary

- Every API request is authenticated, authorized and admitted, and each gate fails with a different status.
- Users are external: a certificate (CN is the name, O the groups), an OIDC token or a cloud identity. ServiceAccounts are the only identities Kubernetes stores.
- ServiceAccount tokens are now bound, audience-scoped and expiring; legacy token Secrets are no longer created; use `kubectl create token`.
- RBAC is additive: Roles and ClusterRoles list allowed actions, bindings attach them to subjects, and the binding decides the scope. Aggregation lets roles grow with CRDs.
- Prove permissions with `kubectl auth can-i --as --as-group`, `--list` and `kubectl auth whoami`, and with real requests.
- Treat Secret reads, `pods/exec`, `impersonate`, `escalate`, `bind`, `nodes/proxy` and wildcards as near cluster-admin.
- C15-L21 shows what a permitted Pod may contain; C15-L22 restricts traffic and protects Secrets; C21 builds the wider security programme.

## 14. Further learning

- Kubernetes documentation (`k8s_docs`): the "Controlling access to the Kubernetes API" and "Using RBAC authorization" pages, https://kubernetes.io/docs/home/ (Kubernetes project).
- Kubernetes Security Checklist (`k8s_security_checklist`): the authentication and RBAC items, https://kubernetes.io/docs/concepts/security/security-checklist/ (Kubernetes project).
- kind (`kind`): configuration and kubeconfig handling, https://kind.sigs.k8s.io/ (Kubernetes SIG Testing).
- Optional: C11-L19 for the pipeline side of the CI deployer, and C21 for identity-provider integration and policy engines.
