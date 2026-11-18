# C15-L36 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: structuring the comparison document</summary>

Use a table for the numerical comparison (cost, support window, pod limit) and prose paragraphs for subjective recommendations. The required sections are: control-plane responsibility, node management recommendation, identity mechanism, storage class choice, estimated monthly control-plane cost, and your recommendation. For the given constraints (AWS-first company, RDS, EU regions, no existing cloud Kubernetes experience), the recommendation should lean toward EKS for the AWS integration, with explicit caveats about the VPC CNI pod limit if the company expects high pod density.
</details>

<details>
<summary>Hint 2: writing the three values files</summary>

Each values file overrides: `storageClassName` (gp2 for EKS, managed-csi for AKS, standard-rwo for GKE), load balancer annotations (AWS NLB for EKS, Azure Standard LB for AKS, GCP Tier 1 for GKE), and the identity annotation key on the ServiceAccount. Use `helm template brewbase -f values-eks.yaml | kubeconform -` to validate offline. `kubeconform` does not require a live cluster.
</details>

<details>
<summary>Hint 3: estimating costs</summary>

EKS control plane: $0.10/hr × 730 hr = ~$73/month per cluster. AKS: $0 for the control plane (but $0.10/hr for the SLA in Standard tier). GKE Standard: $0.10/hr per cluster per month after the first free cluster per billing account. These are control-plane-only costs; compute (nodes) and storage are separate. For the comparison document, cite the pricing page and the date you checked it; prices change.
</details>

<details>
<summary>Hint 4: running kubeconform validation offline</summary>

Install kubeconform: `curl -L https://github.com/yannh/kubeconform/releases/download/v0.6.7/kubeconform-linux-amd64.tar.gz | tar xz`. Run: `helm template brewbase brewbase/ -f values-eks.yaml | kubeconform -kubernetes-version 1.37.0 -strict -`. A clean run exits 0 with no output. Add `-summary` to see counts. Include the validation output (or `echo $?`) in your document appendix.
</details>
