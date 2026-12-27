# terraform-secure-eks

[![CI](https://github.com/ao-sec-dev/terraform-secure-eks/actions/workflows/ci.yml/badge.svg)](https://github.com/ao-sec-dev/terraform-secure-eks/actions/workflows/ci.yml)

An OpenTofu / Terraform module for a hardened Amazon EKS cluster, and a complete example with its VPC. The API endpoint is private, nobody gets implicit admin, one rotating KMS key encrypts Kubernetes Secrets, logs and node volumes, and nodes cannot leak their credentials to pods. Every control is checked by a plan-level test that needs no AWS account, the example is applied to a local AWS emulator on every push, and the code is scanned with Checkov.

## Problem

An EKS cluster created with the defaults, or with a quick-start script, usually has:

- a public API endpoint reachable from the whole internet;
- cluster-admin for whoever ran the create call, managed in the `aws-auth` ConfigMap;
- Kubernetes Secrets protected only by the default etcd encryption, and control plane logs turned off;
- nodes that answer IMDSv1 and let any pod read the node role's credentials, which include the CNI's network permissions.

This module removes those defaults and proves it with tests.

## Architecture

![Project architecture of terraform-secure-eks](docs/images/eks-architecture.svg)

English alt text: A VPC in two availability zones with flow logs to CloudWatch. Public subnets hold only a NAT gateway. The EKS 1.37 control plane has a private endpoint and all five control plane log types enabled. A managed Bottlerocket arm64 node group runs in the private subnets with IMDSv2 required, a hop limit of 1 and KMS-encrypted gp3 volumes; the node role has only the worker and ECR pull policies. Managed add-ons are the VPC CNI with NetworkPolicy and permissions through Pod Identity, the Pod Identity agent, CoreDNS and kube-proxy. One KMS key with rotation encrypts Kubernetes Secrets, the control plane log group and node volumes. Access uses access entries with no admin for the creator. Verification is 12 plan-level tests and Checkov, with a mocked provider and no AWS account.

Texto alternativo (español): Una VPC en dos zonas de disponibilidad con flow logs hacia CloudWatch. Las subredes públicas solo contienen un NAT gateway. El plano de control de EKS 1.37 tiene endpoint privado y los cinco tipos de log del plano de control activos. Un node group gestionado Bottlerocket arm64 corre en las subredes privadas con IMDSv2 obligatorio, límite de saltos 1 y volúmenes gp3 cifrados con KMS; el rol de nodo solo tiene las políticas de worker y de lectura de ECR. Los add-ons gestionados son el VPC CNI con NetworkPolicy y permisos por Pod Identity, el agente de Pod Identity, CoreDNS y kube-proxy. Una clave KMS con rotación cifra los Secrets de Kubernetes, el grupo de logs del plano de control y los volúmenes de los nodos. El acceso usa access entries, sin admin para quien crea el cluster. La verificación son 12 pruebas sobre el plan y Checkov, con un proveedor simulado y sin cuenta de AWS.

Components, controls and trust boundaries: [docs/architecture.md](docs/architecture.md).

## Key decisions

- [0001](docs/decisions/0001-use-opentofu-and-keep-terraform-compatibility.md): run OpenTofu (MPL-2.0) and keep the code compatible with Terraform.
- [0002](docs/decisions/0002-private-endpoint-and-access-entries.md): private API endpoint, access entries only, no implicit admin.
- [0003](docs/decisions/0003-pod-identity-for-the-vpc-cni.md): the VPC CNI gets its permissions through Pod Identity, not the node role.

## Security criteria

Fifteen criteria (`EK-01` to `EK-15`), each with a verification method and a status. See [docs/criteria.md](docs/criteria.md) and the recorded runs in [docs/evidence.md](docs/evidence.md).

## How to run it

### Tests, no AWS account

Prerequisites: [OpenTofu](https://opentofu.org/) 1.8 or later, and optionally [Checkov](https://www.checkov.io/). On macOS: `brew install opentofu checkov`.

```bash
cd modules/eks
tofu init -backend=false
tofu test                 # 12 plan-level tests with a mocked AWS provider

cd ../..
checkov -d . --framework terraform --compact --quiet --skip-path tests
```

Terraform 1.8 or later works too: replace `tofu` with `terraform`.

### Deploy the example

This creates billable resources. Read the cost section first.

```bash
cd examples/complete
cp terraform.tfvars.example terraform.tfvars   # set your region, zones and admin role
tofu init
tofu plan -out=tfplan
tofu apply tfplan
```

The API endpoint is private. Run `kubectl` from inside the VPC: a bastion, a VPN, or an SSM session on a host in the private subnets. The example prints the `aws eks update-kubeconfig` command.

To remove everything: `tofu destroy`. The KMS keys enter a 30-day deletion window.

### Use the module

```hcl
module "eks" {
  source = "github.com/ao-sec-dev/terraform-secure-eks//modules/eks"

  name                    = "platform"
  vpc_id                  = "vpc-0123456789abcdef0"
  private_subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  cluster_admin_role_arns = ["arn:aws:iam::123456789012:role/platform-admin"]
}
```

Pin the source to a tag once releases exist.

## Cost

Approximate on-demand prices in `us-east-1`, before taxes. Check the AWS pricing pages before you apply.

| Item | Rate | Per month (730 h) |
|---|---|---|
| EKS control plane, standard support | USD 0.10 per hour | about USD 73 |
| 2 x `m7g.large` nodes | about USD 0.08 per hour each | about USD 120 |
| NAT gateway | about USD 0.045 per hour, plus data processed | about USD 33 or more |
| CloudWatch logs, KMS keys, EBS | depends on volume | a few USD |

Running the example for one hour costs well under USD 1. Leaving it up costs about USD 230 per month or more.

## Local apply with Floci

[Floci](https://github.com/floci-io/floci) is an open source (MIT) local AWS emulator. It runs the EKS control plane as a k3s container. `tests/floci/run.sh` applies the complete example to it with no AWS account, reads every security setting back through the AWS API, runs `kubectl` as the admin role, checks that a second plan is empty, and destroys everything. CI runs it on every push.

```bash
tests/floci/run.sh    # needs Docker, OpenTofu, the AWS CLI and kubectl
```

The first run found a real bug: the KMS key policy names the Auto Scaling service-linked role, and KMS rejects a policy whose principal does not exist. In a new account the apply would have failed. The module now has `create_autoscaling_service_linked_role` for that case.

## What was not tested

The module has not been applied to a real AWS account. Floci stores the settings as AWS does, but it does not enforce them: any valid IAM identity can reach the Kubernetes API, the "private" endpoint answers on localhost, and the node group is one k3s node. The Floci run proves that the configuration applies, converges and is read back correctly; it does not prove that AWS enforces it. See [docs/criteria.md](docs/criteria.md) for what each status means.

## License

[MIT](LICENSE)
