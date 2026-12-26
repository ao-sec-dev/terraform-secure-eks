# 0003. Give the VPC CNI its permissions through EKS Pod Identity

Status: accepted

## Context

The VPC CNI needs `AmazonEKS_CNI_Policy` to manage network interfaces. The usual setup attaches that policy to the node role, so every pod that can reach the node's instance metadata can use it.

## Options considered

1. **Node role.** Simple. Over-grants every pod on the node.
2. **IRSA.** Scoped to the `aws-node` service account. Needs an OIDC provider and a trust policy per role.
3. **EKS Pod Identity.** Scoped to the service account, no OIDC provider, configured on the add-on.

## Decision

Option 3. The `vpc-cni` add-on has a `pod_identity_association` for `aws-node`, and the node role has only `AmazonEKSWorkerNodePolicy` and `AmazonEC2ContainerRegistryPullOnly`. The launch template sets the instance metadata hop limit to 1, so pods cannot reach the node role either.

## Consequences

- The `eks-pod-identity-agent` add-on must be running before the CNI, so the CNI add-on depends on it.
- Workloads that need AWS access use the same pattern: one role, one association per service account.
