module "eks" {
  source = "../../modules/eks"

  name                    = var.name
  vpc_id                  = aws_vpc.this.id
  private_subnet_ids      = aws_subnet.private[*].id
  cluster_admin_role_arns = var.cluster_admin_role_arns

  create_autoscaling_service_linked_role = var.create_autoscaling_service_linked_role

  tags = { Environment = "demo" }
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "update_kubeconfig" {
  description = "Run from a host inside the VPC (bastion, VPN or SSM session): the API endpoint is private."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}
