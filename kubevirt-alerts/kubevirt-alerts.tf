##############################################################################
# KubeVirt / OpenShift Virtualization alerts as code (Terraform)
#
# The `query` values below are IBM's exact PromQL conditions for the curated
# [KubeVirt] templates, read back from enabled alerts with GET /api/alerts.
#
# Provider: IBM Cloud Monitoring is Sysdig under the hood, so this uses the Sysdig
# Monitor Terraform provider pointed at the IBM regional endpoint. Validate the
# resource/attribute names against the provider version you pin.
#
# Docs: https://registry.terraform.io/providers/sysdiglabs/sysdig/latest/docs
##############################################################################

terraform {
  required_providers {
    sysdig = {
      source  = "sysdiglabs/sysdig"
      version = "~> 1.0" # pin to the version you validate against
    }
  }
}

variable "sysdig_monitor_url" {
  description = "IBM Cloud Monitoring API endpoint for the instance's region."
  type        = string
  default     = "https://eu-de.monitoring.cloud.ibm.com" # Frankfurt; change for another region
}

variable "sysdig_monitor_api_token" {
  description = "IBM Cloud Monitoring (Sysdig) API token for the target instance."
  type        = string
  sensitive   = true
}

variable "notification_channel_id" {
  description = "ID of an existing notification channel to route these alerts to."
  type        = number
}

provider "sysdig" {
  sysdig_monitor_url       = var.sysdig_monitor_url
  sysdig_monitor_api_token = var.sysdig_monitor_api_token
}

locals {
  notify = { id = var.notification_channel_id }
}

# [KubeVirt] High vCPU Wait Time (medium)
resource "sysdig_monitor_alert_v2_prometheus" "high_vcpu_wait_time" {
  name             = "[KubeVirt] High vCPU Wait Time"
  description      = "vCPU delay > 0.15 for 5m — CPU contention on the node."
  severity         = "medium"
  enabled          = true
  duration_seconds = 300
  query            = <<-EOT
    sum by (namespace, name) (
      rate(kubevirt_vmi_vcpu_delay_seconds_total{kube_cluster_name=~".*", kube_namespace_name=~".*"}[5m])
    ) > 0.15
  EOT

  notification_channels { id = local.notify.id }
}

# [KubeVirt] Memory Pressure Low Available Memory (medium)
# kubevirt_vmi_memory_available_bytes is guest-visible → needs qemu-guest-agent.
resource "sysdig_monitor_alert_v2_prometheus" "low_available_memory" {
  name             = "[KubeVirt] Memory Pressure Low Available Memory"
  description      = "Available memory < 15% of domain for 5m. Requires qemu-guest-agent."
  severity         = "medium"
  enabled          = true
  duration_seconds = 300
  query            = <<-EOT
    1 -
    (
      sum by (namespace, name) (
        avg_over_time(kubevirt_vmi_memory_available_bytes{kube_cluster_name=~".*"}[5m])
      )
      /
      sum by (namespace, name) (
        avg_over_time(kubevirt_vmi_memory_domain_bytes{kube_cluster_name=~".*"}[5m])
      )
    ) > 0.85
  EOT

  notification_channels { id = local.notify.id }
}

# [KubeVirt] High Network Error Rate (medium)
resource "sysdig_monitor_alert_v2_prometheus" "high_network_error_rate" {
  name             = "[KubeVirt] High Network Error Rate"
  description      = "Network errors > 1% of traffic for 5m."
  severity         = "medium"
  enabled          = true
  duration_seconds = 300
  query            = <<-EOT
    (
      sum by (namespace, name) (
        rate(kubevirt_vmi_network_transmit_errors_total{kube_cluster_name=~".*"}[10m]) +
        rate(kubevirt_vmi_network_receive_errors_total{kube_cluster_name=~".*"}[10m])
      )
      /
      sum by (namespace, name) (
        rate(kubevirt_vmi_network_transmit_packets_total{kube_cluster_name=~".*"}[10m]) +
        rate(kubevirt_vmi_network_receive_packets_total{kube_cluster_name=~".*"}[10m])
      )
    ) * 100 > 1
  EOT

  notification_channels { id = local.notify.id }
}

# [KubeVirt] Storage I/O Latency High (medium)
# NOTE: IBM's threshold is > 0.1 (100ms); the library subtitle says "50ms".
resource "sysdig_monitor_alert_v2_prometheus" "storage_io_latency_high" {
  name             = "[KubeVirt] Storage I/O Latency High"
  description      = "Average storage I/O latency > 0.1s for 10m."
  severity         = "medium"
  enabled          = true
  duration_seconds = 600
  query            = <<-EOT
    (
      sum by (namespace, name) (
        rate(kubevirt_vmi_storage_write_times_seconds_total{kube_cluster_name=~".*"}[10m]) +
        rate(kubevirt_vmi_storage_read_times_seconds_total{kube_cluster_name=~".*"}[10m])
      )
      /
      sum by (namespace, name) (
        rate(kubevirt_vmi_storage_iops_write_total{kube_cluster_name=~".*"}[10m]) +
        rate(kubevirt_vmi_storage_iops_read_total{kube_cluster_name=~".*"}[10m])
      )
    ) > 0.1
  EOT

  notification_channels { id = local.notify.id }
}

# [KubeVirt] Virtual Machine Instances Not Running (high)
resource "sysdig_monitor_alert_v2_prometheus" "vmi_not_running" {
  name             = "[KubeVirt] Virtual Machine Instances Not Running"
  description      = "A VM is marked running but no instance has been observed for 5m."
  severity         = "high"
  enabled          = true
  duration_seconds = 300
  query            = <<-EOT
    max by (kube_cluster_name, kube_namespace_name, namespace, name) (
      kubevirt_vm_info{status="running", kube_cluster_name=~".*", kube_namespace_name=~".*"}
    )
    unless on (kube_cluster_name, kube_namespace_name, namespace, name)
    max by (kube_cluster_name, kube_namespace_name, namespace, name) (
      max_over_time(kubevirt_vmi_info[5m])
    )
  EOT

  notification_channels { id = local.notify.id }
}
