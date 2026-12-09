# ──── S3 Buckets (conditional on enable_cost_dashboard) ────

resource "aws_s3_bucket" "audit" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = "${module.label.id}-audit-${random_id.suffix.hex}"

  tags = merge(module.label.tags, {
    Name = "${module.label.id}-Audit"
  })
}

resource "aws_s3_bucket_versioning" "audit" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.audit[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "audit" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.audit[0].id

  rule {
    id     = "expire-old-logs"
    status = "Enabled"

    expiration {
      days = 365
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

resource "aws_s3_bucket_public_access_block" "audit" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.audit[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "audit" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.audit[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket" "cost_history" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = "${module.label.id}-cost-history-${random_id.suffix.hex}"

  tags = merge(module.label.tags, {
    Name = "${module.label.id}-CostHistory"
  })
}

resource "aws_s3_bucket_versioning" "cost_history" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_history[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "cost_history" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_history[0].id

  rule {
    id     = "intelligent-tiering-and-expiry"
    status = "Enabled"

    transition {
      days          = 30
      storage_class = "INTELLIGENT_TIERING"
    }

    transition {
      days          = 90
      storage_class = "GLACIER_IR"
    }

    expiration {
      days = 365
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }

  rule {
    id     = "remove-expired-delete-markers"
    status = "Enabled"

    expiration {
      expired_object_delete_marker = true
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }

  rule {
    id     = "expire-athena-results"
    status = "Enabled"

    filter {
      prefix = "athena-results/"
    }

    expiration {
      days = 7
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

resource "aws_s3_bucket_logging" "cost_history" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_history[0].id

  target_bucket = aws_s3_bucket.audit[0].id
  target_prefix = "cost-history-access-logs/"
}

resource "aws_s3_bucket_public_access_block" "cost_history" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_history[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "cost_history" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_history[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket" "cost_dashboard" {
  count         = var.enable_cost_dashboard ? 1 : 0
  bucket        = "${module.label.id}-dashboard-${random_id.suffix.hex}"
  force_destroy = true

  tags = merge(module.label.tags, {
    Name = "${module.label.id}-CostDashboard"
  })
}

resource "aws_s3_bucket_logging" "cost_dashboard" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_dashboard[0].id

  target_bucket = aws_s3_bucket.audit[0].id
  target_prefix = "cost-dashboard-access/"
}

resource "aws_s3_bucket_public_access_block" "cost_dashboard" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_dashboard[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "cost_dashboard" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_dashboard[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "cost_dashboard" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_dashboard[0].id

  rule {
    id     = "expire-superseded-dashboard-assets"
    status = "Enabled"

    filter {
      tag {
        key   = "autospotting:superseded"
        value = "true"
      }
    }

    expiration {
      days = 30
    }
  }
}

resource "aws_s3_bucket_policy" "s3_audit" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.audit[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          aws_s3_bucket.audit[0].arn,
          "${aws_s3_bucket.audit[0].arn}/*",
        ]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      },
      {
        Sid    = "AllowS3ServerAccessLoggingCostHistory"
        Effect = "Allow"
        Principal = {
          Service = "logging.s3.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.audit[0].arn}/cost-history-access-logs/*"
        Condition = {
          ArnLike = {
            "aws:SourceArn" = aws_s3_bucket.cost_history[0].arn
          }
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      },
      {
        Sid    = "AllowS3ServerAccessLoggingCostDashboard"
        Effect = "Allow"
        Principal = {
          Service = "logging.s3.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.audit[0].arn}/cost-dashboard-access/*"
        Condition = {
          ArnLike = {
            "aws:SourceArn" = aws_s3_bucket.cost_dashboard[0].arn
          }
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      }
    ]
  })
}

resource "aws_s3_bucket_policy" "cost_history" {
  count  = var.enable_cost_dashboard ? 1 : 0
  bucket = aws_s3_bucket.cost_history[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          aws_s3_bucket.cost_history[0].arn,
          "${aws_s3_bucket.cost_history[0].arn}/*",
        ]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
    ]
  })
}
