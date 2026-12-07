# Define IBM Cloud Monitoring KubeVirt alerts as code

Create the five curated KubeVirt alerts in IBM Cloud Monitoring from Terraform or Prometheus rules, so the definitions stay in version control.

![Diagram: the Terraform file is applied, and the Prometheus rules file is imported in the Monitoring UI. Both create the five KubeVirt alerts in an IBM Cloud Monitoring instance, which send notifications to an existing channel.](../images/kubevirt-alerts.drawio.svg)

[Download the diagram](../images/kubevirt-alerts.drawio.svg) to edit it in draw.io. Bold names are created when you apply the files; grey is what you keep in version control. The numbers match the key in the diagram: 1 is the five alerts and 2 is the notification channel.

The queries in these files are IBM's exact conditions. The curated enable dialog shows only the scope and the notification channels, so the conditions were read back from the alerts after they were enabled, through the Monitoring REST API. The curated templates in the alerts library are maintained by IBM; with these files you own the definitions and update them when IBM changes a template.

## Terms used in this page

- **Curated alert:** an alert template in the IBM Cloud Monitoring alerts library with a query that IBM defines.
- **PromQL:** the Prometheus query language that the alert conditions use.
- **Sysdig Monitor provider:** the Terraform provider for the Sysdig platform that IBM Cloud Monitoring is built on.
- **Notification channel:** a destination for alert messages, such as email, Slack or a webhook.
- **`qemu-guest-agent`:** a program inside the VM that reports guest-visible values, such as available memory, to the host.

## What is in this folder

The files are in the `kubevirt-alerts` folder. Download them from the [public repository](https://github.com/commsology/rovs-monitoring/tree/main/kubevirt-alerts), or copy them from this page. The Terraform file is shown in full in [The Terraform file](#the-terraform-file).

| File | Purpose |
|---|---|
| [`kubevirt-alerts.prometheus-rules.yaml`](kubevirt-alerts.prometheus-rules.yaml) | Prometheus alerting rules. Import them in the Monitoring UI under Alerts, or manage them through your own Prometheus rule pipeline. |
| [`kubevirt-alerts.tf`](kubevirt-alerts.tf) | Terraform that uses the Sysdig Monitor provider against the IBM Cloud Monitoring regional endpoint. |

## The five alerts

| Alert | Severity | Condition | For |
|---|---|---|---|
| High vCPU Wait Time | medium | vCPU delay rate over 5 minutes exceeds 0.15 | 5 min |
| Memory Pressure Low Available Memory | medium | `1 - available/domain` exceeds 0.85 (available memory under 15%) | 5 min |
| High Network Error Rate | medium | Error-to-packet ratio over 10 minutes, times 100, exceeds 1 | 5 min |
| Storage I/O Latency High | medium | I/O time divided by IOPS over 10 minutes exceeds 0.1 seconds | 10 min |
| Virtual Machine Instances Not Running | high | `kubevirt_vm_info{status="running"}` unless `kubevirt_vmi_info` was seen in 5 minutes | 5 min |

The alerts library subtitle for Storage I/O Latency High reads 50 ms. The stored condition fires at 0.1 seconds (100 ms), and the file keeps IBM's value.

## Before you apply the files

1. **Label names.** The queries group by `kube_cluster_name`, `kube_namespace_name` and `name`, which are labels that IBM Cloud Monitoring adds. Raw KubeVirt metrics in Prometheus often use `cluster`, `namespace` and `name`. Check the labels of your instance under Explore in the Monitoring UI and change the queries to match.
2. **Guest agent.** Memory Pressure Low Available Memory reads metrics that need `qemu-guest-agent` inside the VM. Without it the series are absent and the alert cannot evaluate.
3. **Scope matchers.** The matchers `{kube_cluster_name=~".*", kube_namespace_name=~".*"}` are IBM's "any" scope and match everything. Narrow or remove them to target specific clusters or namespaces.

## The Terraform file

This is the complete `kubevirt-alerts.tf`. Save it in an empty folder under that name.

```hcl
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
```

## Apply the Terraform

Set the API token and an existing notification channel, then run Terraform. The Monitoring API token is in the user settings of the Monitoring UI. The endpoint is `https://<region>.monitoring.cloud.ibm.com`, where `<region>` is the region of your instance. The file defaults to `eu-de`, so override `sysdig_monitor_url` for another region.

```bash
export TF_VAR_sysdig_monitor_api_token="<IBM Cloud Monitoring API token>"
export TF_VAR_notification_channel_id="<existing channel id>"

terraform init
terraform plan
terraform apply
```

The Terraform file defines five alert resources. The `sysdig_monitor_alert_v2_prometheus` schema has changed between provider releases, in the attribute names for severity, notification channels and duration. Pin the provider version in the `required_providers` block of the file to the release you apply with.

## Read the conditions from your own instance

IBM's PromQL is not visible before an alert is enabled. To capture it again after IBM updates a template, enable each curated alert once with scope "any" and no channel, then read every definition in one call:

```bash
TOKEN=$(curl -s -X POST https://iam.cloud.ibm.com/identity/token \
  -H 'Content-Type: application/x-www-form-urlencoded' \
  -d "grant_type=urn:ibm:params:oauth:grant-type:apikey&apikey=$IC_API_KEY" \
  | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')
curl -s https://<region>.monitoring.cloud.ibm.com/api/alerts \
  -H "Authorization: Bearer $TOKEN" -H "IBMInstanceID: <instance-guid>"
```

Each alert in the response has `type: PROMETHEUS`, the exact `condition` string and a `timespan` in microseconds. Delete the temporary alerts afterwards with `DELETE /api/alerts/<id>`.

## Next steps

To remove the alerts that Terraform created, run `terraform destroy`. To remove imported rules, delete them in the Monitoring UI under Alerts.

For the dashboards and the UI path to the same alerts, see [Monitor OpenShift Virtualization VMs in IBM Cloud Monitoring](https://www.commsology.com/tutorials/rovs-monitoring/).

## Where these come from

- [IBM Cloud Monitoring documentation](https://cloud.ibm.com/docs/monitoring)
- [Alerts library](https://cloud.ibm.com/docs/monitoring?topic=monitoring-alert-library)
- [Sysdig Terraform provider](https://registry.terraform.io/providers/sysdiglabs/sysdig/latest/docs)
