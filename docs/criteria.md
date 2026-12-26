# Criteria for terraform-secure-eks

Each criterion states how it is verified.

Status values:

- **Verified (plan):** a `tofu test` assertion on the plan proves the configuration. AWS was mocked; the behavior of the real service was not tested.
- **Verified (scan):** Checkov reports no failure for it.
- **Reviewed:** checked by reading the code.

| ID | Requirement | Verification | Status |
|---|---|---|---|
| EK-01 | The API endpoint is private by default | `private_endpoint_by_default` | Verified (plan) |
| EK-02 | A public endpoint is never open to `0.0.0.0/0`, and needs a CIDR list | `rejects_open_public_endpoint`, `public_endpoint_needs_cidrs`, `public_endpoint_with_cidrs_is_allowed` | Verified (plan) |
| EK-03 | Kubernetes Secrets are encrypted with a customer managed key that rotates | `secrets_encrypted_with_rotating_key` | Verified (plan) |
| EK-04 | All control plane logs are on and kept for 365 days or more | `all_control_plane_logs_enabled` | Verified (plan) |
| EK-05 | No implicit admin; access only through access entries | `no_implicit_admin`, `admin_roles_become_access_entries` | Verified (plan) |
| EK-06 | Nodes require IMDSv2 and pods cannot reach node credentials | `nodes_require_imdsv2_and_block_pod_access` | Verified (plan) |
| EK-07 | Node volumes are encrypted | `nodes_require_imdsv2_and_block_pod_access` | Verified (plan) |
| EK-08 | The CNI policy is not on the node role | `cni_policy_not_on_node_role` | Verified (plan) |
| EK-09 | NetworkPolicy is enforced | `network_policy_enforced` | Verified (plan) |
| EK-10 | The cluster spans at least two zones | `rejects_single_subnet` | Verified (plan) |
| EK-11 | The example VPC has flow logs and a default security group with no rules | `aws_flow_log.this` and `aws_default_security_group.this` in `examples/complete/network.tf`. Checkov passes the encryption and retention checks on the flow log group | Reviewed |
| EK-12 | No secret is committed | gitleaks in CI | Verified (scan) |

Every assertion was checked to fail when its control is removed. Two examples are recorded in [evidence.md](evidence.md).
