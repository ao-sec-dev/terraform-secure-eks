# Evidence

Local runs, recorded on 2026-12-26. Tools: OpenTofu 1.13.13, AWS provider 6.75.0, Checkov 3.4.15. The plan tests mock AWS. The Floci run applies the example to a local AWS emulator. Nothing was applied to a real account.

## Plan-level tests (EK-01 to EK-10)

```
$ cd modules/eks && tofu test
  run "private_endpoint_by_default"... pass
  run "secrets_encrypted_with_rotating_key"... pass
  run "all_control_plane_logs_enabled"... pass
  run "no_implicit_admin"... pass
  run "admin_roles_become_access_entries"... pass
  run "nodes_require_imdsv2_and_block_pod_access"... pass
  run "cni_policy_not_on_node_role"... pass
  run "network_policy_enforced"... pass
  run "rejects_open_public_endpoint"... pass
  run "public_endpoint_needs_cidrs"... pass
  run "public_endpoint_with_cidrs_is_allowed"... pass
  run "rejects_single_subnet"... pass
Success! 12 passed, 0 failed.
```

## The tests fail when a control is removed

IMDSv2 changed from `required` to `optional` in `nodes.tf`:

```
  run "nodes_require_imdsv2_and_block_pod_access"... fail
Failure! 11 passed, 1 failed.
```

Implicit admin turned on in `main.tf`:

```
  run "no_implicit_admin"... fail
Failure! 11 passed, 1 failed.
```

Both changes were reverted after the run.

## Checkov

```
$ checkov -d . --framework terraform --compact --quiet --skip-path tests
Passed checks: 111, Failed checks: 0, Skipped checks: 7
```

The seven skips are documented next to the code: three KMS key policy checks in each of the two key policies, and the EKS version check (`CKV_AWS_339`), whose list of versions in Checkov 3.4.15 ends at 1.35.

## Validate

```
$ cd examples/complete && tofu validate
Success! The configuration is valid.
```

## Apply to Floci (EK-01, EK-03 to EK-09, EK-13, EK-14)

Floci 2.7.0, run with `tests/floci/run.sh`:

```
PASS: apply: Resources: 40 added
PASS: cluster is ACTIVE
PASS: private endpoint on
PASS: public endpoint off
PASS: Secrets encrypted with the module's KMS key
PASS: KMS key rotation on
PASS: five control plane log types
PASS: log group kept 365 days
PASS: authentication mode API
PASS: no admin for the creator
PASS: one access entry, for the admin role
PASS: IMDSv2 required
PASS: IMDS hop limit 1
PASS: node volume encrypted
PASS: four managed add-ons
PASS: VPC CNI enforces NetworkPolicy
PASS: VPC CNI uses Pod Identity for aws-node
PASS: node role has no CNI policy
PASS: kubectl as the admin role reaches the API and sees a Ready node
PASS: second plan has no changes
PASS: all Floci checks passed
destroyed every resource
```

### What the first Floci run found

The first apply failed:

```
Error: creating KMS Key: ... MalformedPolicyDocumentException: Policy contains a statement with one or more invalid principals.
```

The key policy names `AWSServiceRoleForAutoScaling`, and KMS rejects a policy whose principal does not exist. AWS behaves the same way, so the module would have failed in a new account. A first fix created the role when a data source found it missing; the second plan then wanted to destroy it, because once created the role was no longer missing. The module now takes an explicit `create_autoscaling_service_linked_role` variable, and the second plan is empty.

### What Floci does not prove

A second IAM role with no access entry could also run `kubectl get nodes`. Floci accepts any valid IAM identity on the Kubernetes API, so it does not enforce access entries (EK-15). It also serves the "private" endpoint on localhost and runs one k3s node for the node group. These need a real account.
