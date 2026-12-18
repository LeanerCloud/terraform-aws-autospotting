# AutoSpotting

Automatically convert your existing Auto Scaling groups to significantly cheaper spot instances with minimal (often zero) configuration changes.

See [https://github.com/autospotting/autospotting](https://github.com/autospotting/autospotting) for details.

## Using the terraform-aws-autospotting module

- [AutoSpotting](#autospotting)
  - [Using the terraform-aws-autospotting module](#using-the-terraform-aws-autospotting-module)
    - [Sources](#sources)
    - [Setting variables](#setting-variables)
    - [Multiple installations](#multiple-installations)
    - [Logs or Troubleshooting](#logs-or-troubleshooting)

### Sources

This module can be used from the Terraform Registry or directly from this
repository.

The installer defaults to the latest stable version of AutoSpotting available on
the AWS Marketplace. In order to use it you first need to
[subscribe](https://aws.amazon.com/marketplace/pp/prodview-6uj4pruhgmun6) to
it.

Alternatively you can build your own image as described in the
[documentation](https://github.com/AutoSpotting/AutoSpotting/blob/master/CUSTOM_BUILDS.md),
but this comes without any support unless you're trying to contribute code via pull
requests.

Using from the Terraform Registry:

```hcl
module "autospotting" {
  source  = "AutoSpotting/autospotting/aws"
  # version = "0.1.2"
}
```

Using from this repository:

```hcl
module "autospotting" {
  source = "github.com/autospotting/terraform-aws-autospotting?ref=master" # or ref=0.1.2, etc.
}
```

Notes:

- If the first run gives this error message `Error: Provider produced
  inconsistent final plan`, this is expected because we generate a Dockerfile
  from Terraform (it's a long story). Just re-run Terraform and it should work
  on a second run. Sorry about this!
- At runtime the code will run against all other enabled regions.
- New releases of this module have been tested with Terraform 1.0 or newer, YMMV
  with older versions.

### Setting variables

Available variables are defined in the [variables file](variables.tf). To change the defaults, just pass in the relevant variables:

```hcl
module "autospotting" {
  source                                = "github.com/autospotting/terraform-aws-autospotting"
  autospotting_min_on_demand_percentage = "33.3"
  lambda_memory_size                    = 1024
}
```

Or you can pass them in on the command line:

``` shell
 terraform apply \
   -var autospotting_min_on_demand_percentage="33.3" \
   -var lambda_memory_size=1024
```

### AWS GovCloud (untested)

When the module is applied in the `aws-us-gov` partition, the Lambda `REGIONS`
setting and the regional resources use `govcloud_regions` (default
`["us-gov-west-1", "us-gov-east-1"]`) instead of `autospotting_regions_enabled`,
which applies to the commercial partition only. This has not been tested in a
GovCloud account. Known caveats:

- `lambda_source_ecr` defaults to the commercial AWS Marketplace registry, which
  GovCloud cannot pull from. Point it at a registry reachable from GovCloud that
  holds a copy of the image. `modules/autospotting/docker.tf` also hard-codes a
  `us-east-1` provider alias for the source registry token, so the commercial
  endpoint is used even with GovCloud credentials and no image source works in
  GovCloud until that is changed (for example by deriving the region from the
  `lambda_source_ecr` hostname). `lambda_use_public_ecr` cannot work in GovCloud
  because ECR Public only exists in `us-east-1`.
- `premium_features` (`modules/autospotting/main.tf`) is only enabled for the
  commercial Marketplace registry and the LeanerCloud ECR account ids, so an
  image mirrored to your own ECR silently runs with it disabled (no SaaS mode,
  customer accounts or premium features).
- The first `terraform apply` in GovCloud creates no regional resources and
  reports no error, because the tracked `modules/regional/regional.tf` and
  `providers.tf` contain no GovCloud regions. The Lambda runs with the GovCloud
  `REGIONS` but receives no events until a second apply uses the regenerated
  files. Apply twice and check that the regional EventBridge rules exist.
- The CloudFront dashboard, Fargate tasks and other services used by the module
  have not been verified in GovCloud. The `aws-cn` partition is not supported
  or tested: it takes the commercial branch, and the ECR default and registry
  assumptions are not adapted.

### Multiple installations

You can change the names of the resources terraform will create – or run multiple instances of autospotting that target different ASGs – by using the label variables:

```hcl
module "autospotting_storage" {
  source                              = "github.com/autospotting/terraform-aws-autospotting"
  label_name                          = "autospotting_storage"
  autospotting_allowed_instance_types = "i3.*"
  autospotting_tag_filters            = "spot-enabled=true,storage-optimized=true,"
}

module "autospotting_dev_memory" {
  source                              = "github.com/autospotting/terraform-aws-autospotting"
  label_name                          = "autospotting_memory"
  label_environment                   = "dev"
  autospotting_allowed_instance_types = "r5*"
  autospotting_tag_filters            = "spot-enabled=true,memory-optimized=true,environment=dev,"
}
```

### Logs or Troubleshooting

To check logs and troubleshoot issues, you can go to the `/aws/lambda/<your_lambda_function_name>` CloudWatch Log group.
