# Architecture of terraform-secure-eks

![EKS architecture](images/eks-architecture.svg)

## Layout

| Path | Role |
|---|---|
| `modules/eks/` | The module. It takes a VPC and private subnets and creates the cluster, IAM roles, KMS key, log group, node group and add-ons |
| `modules/eks/tests/` | `tofu test` files with a mocked AWS provider |
| `examples/complete/` | A VPC in two zones (private subnets, one NAT gateway, flow logs) that calls the module |
| `tests/floci/` | Applies `examples/complete` to Floci, a local AWS emulator, and checks the result |

## Controls in the module

| Area | Control | File |
|---|---|---|
| Network | Private endpoint on; public endpoint off unless CIDRs are given, `0.0.0.0/0` rejected | `main.tf`, `variables.tf` |
| Network | Control plane interfaces and nodes in private subnets only | `main.tf`, `nodes.tf` |
| Network | VPC CNI enforces Kubernetes NetworkPolicy | `addons.tf` |
| Identity | `authentication_mode = "API"`, no admin for the creator, admins through access entries | `main.tf` |
| Identity | Node role has only the worker and ECR pull policies; the CNI uses Pod Identity | `iam.tf`, `addons.tf` |
| Identity | IMDSv2 required, hop limit 1 | `nodes.tf` |
| Encryption | One customer managed KMS key with rotation for Secrets, logs and node volumes | `kms.tf`, `main.tf`, `nodes.tf` |
| Logging | All five control plane log types, kept 365 days, encrypted | `main.tf` |
| Operations | Managed add-ons only (`bootstrap_self_managed_addons = false`), standard support upgrade policy | `main.tf`, `addons.tf` |
| Nodes | Bottlerocket: minimal, read-only root, image-based updates | `variables.tf` |

## Trust boundaries

- **AWS account to cluster.** Only roles listed in `cluster_admin_role_arns` reach the Kubernetes API, and only from inside the VPC unless a CIDR list opens the public endpoint.
- **Node to pod.** The hop limit stops pods from reading the node role. Pods that need AWS access get their own Pod Identity association.
- **Cluster to KMS.** The key policy gives the account root administration, CloudWatch Logs use limited to this cluster's log group, and the Auto Scaling service-linked role use for node volumes. EKS uses the key through the cluster role's grant.

## Limits

- Floci, the emulator used in CI, does not enforce access entries, endpoint access, encryption or IMDS settings. It only stores them. Enforcement is tested only on a real account.
- One NAT gateway in the example. If its zone fails, nodes in the other zone lose egress. Production uses one per zone, or VPC endpoints.
- The cluster security group is the one EKS creates. Extra rules are not managed here.
- The module does not install workload policies. Admission rules live in `k8s-policy-as-code`.
- Checkov 3.4.15 does not know EKS 1.37 yet, so `CKV_AWS_339` is skipped with a comment. Three KMS key policy checks are skipped too: in a key policy, `*` as the resource means the key itself.
