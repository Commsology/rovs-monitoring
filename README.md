# Monitor OpenShift Virtualization VMs with IBM Cloud Monitoring

A tutorial and a set of alert definitions for watching virtual machines (VMs) on Red Hat OpenShift Virtualization in IBM Cloud Monitoring. The tutorial takes about 15 minutes. It opens the two KubeVirt dashboards, drills from the fleet to one VM, and enables the five recommended KubeVirt alerts. The alert files hold the same five alerts as Prometheus rules and as Terraform, for people who keep monitoring in version control.

This is not an IBM product and is not supported by IBM or Red Hat. It is a written tutorial and example files. There is no program to build.

## Status

The tutorial was written against one IBM Cloud Monitoring instance in the Frankfurt (eu-de) region and one OpenShift Virtualization cluster. The alert queries were read back from the curated alerts on that instance. IBM can change the curated templates, so check the queries against your own instance before you rely on them. The Terraform file is an example: pin the Sysdig provider version that you test against, because its alert resource has changed between releases.

## Requirements

- An OpenShift Virtualization environment: the managed Red Hat OpenShift Virtualization Service (ROVS), or the OpenShift Virtualization add-on on Red Hat OpenShift on IBM Cloud.
- The IBM Cloud Monitoring agent running on the cluster, in the `ibm-observe` namespace.
- Platform role Viewer and service role Writer on the IBM Cloud Monitoring instance.
- To use the alert files: Terraform and an IBM Cloud Monitoring API token, or a Prometheus rule pipeline.

## What is here

| Path | What it holds |
|---|---|
| `tutorial-monitor-openshift-virtualization-vms.md` | The tutorial. |
| `kubevirt-alerts/` | The five alerts as `kubevirt-alerts.prometheus-rules.yaml` and `kubevirt-alerts.tf`, with a README that explains them. |
| `images/` | Screenshots and diagrams that the pages use. |

## Use the tutorial

Open `tutorial-monitor-openshift-virtualization-vms.md` and follow the steps, or read the same page on the site.

## Use the alert files

Set your own values; nothing in the files is a real token or instance.

```
export TF_VAR_sysdig_monitor_api_token="<IBM Cloud Monitoring API token>"
export TF_VAR_notification_channel_id="<existing notification channel id>"
terraform init
terraform plan
terraform apply
```

The `sysdig_monitor_url` variable defaults to the Frankfurt endpoint. Override it for another region. The alert README lists the label names to check against your instance first.

## Read it on the site

The tutorial is also published at https://www.commsology.com/tutorials/rovs-monitoring/.

## Licence

Apache License 2.0. See `LICENSE`.

## Contributions

Pull requests and issues are not accepted here. This repository is published from a private source repository, and the next publish replaces its files. For contact, use the site.
