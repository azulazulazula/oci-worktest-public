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

variable "compartment_ocid" { type = string }
variable "availability_domain" { type = string }
variable "amd_image_ocid" { type = string }
variable "arm_image_ocid" { type = string }
variable "ssh_public_key" { type = string }

variable "deploy_private_tier" {
  description = "Deploy the private subnet, NAT Gateway, Drupal, and PostgreSQL."
  type        = bool
  default     = true
}

variable "admin_cidr" {
  description = "Single trusted IPv4 address in CIDR format for SSH."
  type        = string
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32")
    error_message = "Provide one IPv4 address with a /32 prefix."
  }
}

locals {
  nodes = {
    nginx = {
      shape = "VM.Standard.E2.1.Micro"
      ip    = "10.42.10.10"
    }
    drupal = {
      shape = "VM.Standard.A1.Flex"
      ip    = "10.42.20.10"
    }
    postgres = {
      shape = "VM.Standard.A1.Flex"
      ip    = "10.42.20.20"
    }
  }
  ingress = {
    proxy_ssh  = { target = "nginx", source = var.admin_cidr, type = "CIDR_BLOCK", port = 22 }
    drupal_ssh = { target = "drupal", source = "nginx", type = "NETWORK_SECURITY_GROUP", port = 22 }
    db_ssh     = { target = "postgres", source = "nginx", type = "NETWORK_SECURITY_GROUP", port = 22 }
    drupal_web = { target = "drupal", source = "nginx", type = "NETWORK_SECURITY_GROUP", port = 8080 }
    drupal_db  = { target = "postgres", source = "drupal", type = "NETWORK_SECURITY_GROUP", port = 5432 }
  }
}

resource "oci_core_vcn" "site" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = ["10.42.0.0/16"]
  display_name   = "drupal-site"
  dns_label      = "drupalsite"
}

resource "oci_core_internet_gateway" "site" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.site.id
  display_name   = "drupal-public-egress"
  enabled        = true
}

resource "oci_core_nat_gateway" "site" {
  count          = var.deploy_private_tier ? 1 : 0
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.site.id
  display_name   = "drupal-private-egress"
}

moved {
  from = oci_core_nat_gateway.site
  to   = oci_core_nat_gateway.site[0]
}

resource "oci_core_route_table" "site" {
  for_each = merge(
    { public = oci_core_internet_gateway.site.id },
    var.deploy_private_tier ? { private = oci_core_nat_gateway.site[0].id } : {},
  )
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.site.id
  display_name   = "drupal-${each.key}"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = each.value
  }
}

resource "oci_core_security_list" "empty" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.site.id
  display_name   = "drupal-use-nsg-only"
}

resource "oci_core_subnet" "site" {
  for_each = merge(
    { public = "10.42.10.0/24" },
    var.deploy_private_tier ? { private = "10.42.20.0/24" } : {},
  )
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.site.id
  cidr_block                 = each.value
  display_name               = "drupal-${each.key}"
  dns_label                  = each.key
  prohibit_public_ip_on_vnic = each.key == "private"
  route_table_id             = oci_core_route_table.site[each.key].id
  security_list_ids          = [oci_core_security_list.empty.id]
}

resource "oci_core_network_security_group" "node" {
  for_each       = local.nodes
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.site.id
  display_name   = "drupal-${each.key}"
}

resource "oci_core_network_security_group_security_rule" "ingress" {
  for_each                  = local.ingress
  network_security_group_id = oci_core_network_security_group.node[each.value.target].id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = each.value.type == "CIDR_BLOCK" ? each.value.source : oci_core_network_security_group.node[each.value.source].id
  source_type               = each.value.type

  tcp_options {
    destination_port_range {
      min = each.value.port
      max = each.value.port
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress" {
  for_each                  = local.nodes
  network_security_group_id = oci_core_network_security_group.node[each.key].id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
}

resource "oci_core_instance" "node" {
  for_each            = { for name, node in local.nodes : name => node if name == "nginx" || var.deploy_private_tier }
  availability_domain = var.availability_domain
  compartment_id      = var.compartment_ocid
  display_name        = "drupal-${each.key}"
  shape               = each.value.shape

  dynamic "shape_config" {
    for_each = each.key == "nginx" ? [] : [1]
    content {
      ocpus         = 1
      memory_in_gbs = 6
    }
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.site[each.key == "nginx" ? "public" : "private"].id
    assign_public_ip = each.key == "nginx"
    private_ip       = each.value.ip
    nsg_ids          = [oci_core_network_security_group.node[each.key].id]
  }

  source_details {
    source_type             = "image"
    source_id               = each.key == "nginx" ? var.amd_image_ocid : var.arm_image_ocid
    boot_volume_size_in_gbs = 50
    boot_volume_vpus_per_gb = 10
  }

  metadata = {
    ssh_authorized_keys = trimspace(var.ssh_public_key)
    user_data = base64encode(templatefile("${path.module}/bootstrap/${each.key}.sh.tftpl", {
      proxy_ip  = local.nodes.nginx.ip
      drupal_ip = local.nodes.drupal.ip
      db_ip     = local.nodes.postgres.ip
    }))
  }

  depends_on = [
    oci_core_network_security_group_security_rule.ingress,
    oci_core_network_security_group_security_rule.egress,
  ]
}

output "nginx_public_ip" {
  description = "SSH entry point and a future HTTPS endpoint."
  value       = oci_core_instance.node["nginx"].public_ip
}

output "private_ips" {
  value = { for name, node in oci_core_instance.node : name => node.private_ip }
}
