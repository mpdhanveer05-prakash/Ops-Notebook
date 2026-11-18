# L13 Practical Assignment — Reference Solution

```go
// podstatus/check.go

package podstatus

import corev1 "k8s.io/api/core/v1"

type Issue struct {
    PodName       string
    ContainerName string
    Reason        string
    RestartCount  int32
}

// CheckPod returns issues for a pod: not-ready containers and CrashLoopBackOff containers
// whose restart count exceeds restartThreshold.
func CheckPod(pod *corev1.Pod, restartThreshold int32) []Issue {
    var issues []Issue

    // Check readiness condition
    ready := false
    for _, c := range pod.Status.Conditions {
        if c.Type == corev1.PodReady && c.Status == corev1.ConditionTrue {
            ready = true
        }
    }
    if !ready {
        issues = append(issues, Issue{
            PodName: pod.Name,
            Reason:  "NotReady",
        })
    }

    // Check container statuses
    for _, cs := range pod.Status.ContainerStatuses {
        if cs.State.Waiting != nil && cs.State.Waiting.Reason == "CrashLoopBackOff" {
            if cs.RestartCount > restartThreshold {
                issues = append(issues, Issue{
                    PodName:       pod.Name,
                    ContainerName: cs.Name,
                    Reason:        "CrashLoopBackOff",
                    RestartCount:  cs.RestartCount,
                })
            }
        }
    }

    return issues
}

// podstatus/check_test.go

package podstatus_test

import (
    "testing"
    corev1 "k8s.io/api/core/v1"
)

func TestCheckPod(t *testing.T) {
    tests := []struct {
        name             string
        pod              *corev1.Pod
        restartThreshold int32
        wantIssues       int
    }{
        {
            name: "healthy pod",
            pod: &corev1.Pod{
                Status: corev1.PodStatus{
                    Conditions: []corev1.PodCondition{{
                        Type:   corev1.PodReady,
                        Status: corev1.ConditionTrue,
                    }},
                },
            },
            wantIssues: 0,
        },
        {
            name: "crashloop above threshold",
            pod: &corev1.Pod{
                Status: corev1.PodStatus{
                    ContainerStatuses: []corev1.ContainerStatus{{
                        Name: "app",
                        State: corev1.ContainerState{
                            Waiting: &corev1.ContainerStateWaiting{Reason: "CrashLoopBackOff"},
                        },
                        RestartCount: 7,
                    }},
                },
            },
            restartThreshold: 5,
            wantIssues:       2, // NotReady + CrashLoopBackOff
        },
        {
            name: "crashloop below threshold",
            pod: &corev1.Pod{
                Status: corev1.PodStatus{
                    ContainerStatuses: []corev1.ContainerStatus{{
                        Name: "app",
                        State: corev1.ContainerState{
                            Waiting: &corev1.ContainerStateWaiting{Reason: "CrashLoopBackOff"},
                        },
                        RestartCount: 3,
                    }},
                },
            },
            restartThreshold: 5,
            wantIssues:       1, // only NotReady, crash below threshold
        },
    }
    for _, tt := range tests {
        t.Run(tt.name, func(t *testing.T) {
            got := CheckPod(tt.pod, tt.restartThreshold)
            if len(got) != tt.wantIssues {
                t.Errorf("got %d issues, want %d: %+v", len(got), tt.wantIssues, got)
            }
        })
    }
}
```
