output "cell_endpoints" {
  description = "Standardized cloud-agnostic endpoint contract consumed by charts/integrena-cell."
  value = {
    cluster_name            = aws_eks_cluster.cell.name
    postgres_host           = aws_db_instance.postgres.address
    postgres_port           = aws_db_instance.postgres.port
    kafka_bootstrap_servers = aws_msk_cluster.storm_bus.bootstrap_brokers_sasl_iam
    object_store_scheme     = "s3"
    object_store_endpoint   = "https://s3.${var.aws_region}.amazonaws.com"
    object_store_bucket     = aws_s3_bucket.data.bucket
    object_store_allow_http = false
  }
}

output "secret_store_config" {
  description = "External Secrets Operator (ESO) backend metadata for AWS Secrets Manager."
  value = {
    provider         = "aws"
    region           = var.aws_region
    kms_key_arn      = aws_kms_key.cell.arn
    db_secret_arn    = try(aws_db_instance.postgres.master_user_secret[0].secret_arn, "")
    eso_role_arn     = aws_iam_role.eso.arn
    secret_store_ref = "utility-secret-store"
  }
}

output "irsa_role_arns" {
  description = "Least-privilege AWS IRSA IAM Role ARNs mapped to Kubernetes ServiceAccounts."
  value = {
    oidc_provider_arn = aws_iam_openid_connect_provider.eks.arn
    eso               = aws_iam_role.eso.arn
    ami_bulk          = aws_iam_role.ami_bulk.arn
    api_readonly      = aws_iam_role.api_readonly.arn
  }
}

output "network_routing" {
  description = "Private VPC routing hooks for customer Transit Gateway / Firewall egress integration."
  value = {
    vpc_id                 = aws_vpc.cell.id
    private_route_table_id = aws_route_table.private.id
    s3_vpc_endpoint_id     = aws_vpc_endpoint.s3.id
  }
}

output "argocd_bootstrap_info" {
  description = "Per-Customer In-Cluster Argo CD deployment status."
  value = {
    bootstrapped  = var.bootstrap_argocd
    namespace     = "argocd"
    chart_version = var.argocd_chart_version
  }
}
