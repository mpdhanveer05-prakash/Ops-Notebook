# L13 Practical Assignment — Hints

## Hint 1: Detecting CrashLoopBackOff
Iterate over `pod.Status.ContainerStatuses` and check:
```go
for _, cs := range pod.Status.ContainerStatuses {
    if cs.State.Waiting != nil && cs.State.Waiting.Reason == "CrashLoopBackOff" {
        // report this container
    }
}
```

## Hint 2: Restart count threshold
Add a `--restart-threshold` flag (default 0 = report all). Only report if `cs.RestartCount > restartThreshold`.

## Hint 3: Table-driven tests
Your detection logic (is a pod crashing? is restart count over threshold?) does not need a real cluster. Test it with a `corev1.Pod` struct built inline:
```go
pod := &corev1.Pod{
    Status: corev1.PodStatus{
        ContainerStatuses: []corev1.ContainerStatus{{
            State: corev1.ContainerState{
                Waiting: &corev1.ContainerStateWaiting{Reason: "CrashLoopBackOff"},
            },
            RestartCount: 7,
        }},
    },
}
```

## Hint 4: No new RBAC needed
CrashLoopBackOff information is in `pod.Status.ContainerStatuses`, which is included in a standard pod GET/LIST response. The existing `get`, `list`, `watch` on `pods` is sufficient.

## Hint 5: Multiple container statuses
A pod can have multiple containers (sidecar pattern). Check all container statuses, not just index 0.
