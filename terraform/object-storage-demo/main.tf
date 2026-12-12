terraform {
  required_version = ">= 1.5.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 8.0"
    }
  }
}

provider "oci" {
  region = "ap-tokyo-1"
}

variable "compartment_ocid" {
  description = "OCID of the compartment where the bucket will be created."
  type        = string
}

variable "bucket_name" {
  description = "Name of a new Standard Object Storage bucket."
  type        = string
  default     = "oci-worktest-rm-demo"
}

data "oci_objectstorage_namespace" "current" {}

resource "oci_objectstorage_bucket" "demo" {
  compartment_id = var.compartment_ocid
  namespace      = data.oci_objectstorage_namespace.current.namespace
  name           = var.bucket_name
  access_type    = "NoPublicAccess"
  storage_tier   = "Standard"
}

output "bucket_name" {
  description = "Name of the provisioned bucket."
  value       = oci_objectstorage_bucket.demo.name
}
