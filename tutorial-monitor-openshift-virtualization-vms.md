# Monitor OpenShift Virtualization VMs in IBM Cloud Monitoring

Open the KubeVirt dashboards in IBM Cloud Monitoring, drill from the fleet to one virtual machine (VM), and enable the five KubeVirt alerts in the library.

![Diagram: a virtual machine in a ROVS cluster exposes kubevirt_vmi metrics. The monitoring agent in the ibm-observe namespace sends them to an IBM Cloud Monitoring instance, which holds two dashboards and the KubeVirt alerts. The agent's metrics feed both the dashboards and the alerts library, and each alert sends its notification to a channel such as email, Slack or a webhook.](images/monitor-openshift-virtualization-vms.drawio.svg)

[Download the diagram](images/monitor-openshift-virtualization-vms.drawio.svg) to edit it in draw.io. Bold names are what you open or enable in this tutorial; grey is the cluster, which must already run the monitoring agent. The numbers match the key in the diagram: 1 is the two dashboards, 2 is the five alert templates, and 3 is the notification channel.

Red Hat OpenShift Virtualization Service (ROVS) runs virtual machines beside containers on OpenShift. With the curated KubeVirt integration, IBM Cloud Monitoring shows the CPU, memory, network and storage use of those VMs, with ready-made dashboards and alert templates. The tutorial takes about 15 minutes and assumes some familiarity with the IBM Cloud console.

By the end of this tutorial you will have:

- Opened the two OpenShift Virtualization dashboards.
- Drilled from a fleet-wide view to a single VM.
- Enabled the KubeVirt alerts from the alerts library.
- Learned what each metric measures and what it does not.

## Terms used in this tutorial

- **ROVS (Red Hat OpenShift Virtualization Service):** the managed IBM Cloud service that runs VMs on OpenShift.
- **KubeVirt:** the open-source project that OpenShift Virtualization uses to run a VM as a Kubernetes object.
- **`virt-launcher` pod:** the pod that holds the QEMU/KVM process of one VM on a worker node.
- **QEMU guest agent (`qemu-guest-agent`):** a small program inside the VM that reports guest-visible values, such as available memory and file system use, to the host.
- **vCPU wait (delay):** the time a VM's virtual CPU is ready to run but the node has not scheduled it.
- **Alerts library:** the list of alert templates that IBM Cloud Monitoring provides. A curated alert has a query that IBM defines and maintains.
- **Notification channel:** a destination for alert messages, such as email, Slack, PagerDuty or a webhook.
- **PromQL:** the Prometheus query language that alert conditions use.

## Before you begin

The tutorial assumes the monitoring agent already runs on the cluster. You need:

| Requirement | Detail |
|---|---|
| An OpenShift Virtualization environment | The managed ROVS, or the OpenShift Virtualization add-on on Red Hat OpenShift on IBM Cloud (ROKS). The steps are the same for both. |
| The IBM Cloud Monitoring agent on the cluster | The Sysdig-based agent in the `ibm-observe` namespace. When it runs, the KubeVirt integration finds the virtualization metrics endpoints without manual scrape configuration. |
| IAM access to the monitoring instance | Platform role Viewer and service role Writer on the IBM Cloud Monitoring service. |
| The QEMU guest agent in each VM | `qemu-guest-agent` is part of the default OpenShift Virtualization templates. It supplies the available-memory and file system panels. |

If the agent is not deployed, install it first by following the [IBM Cloud Monitoring documentation](https://cloud.ibm.com/docs/monitoring). The dashboards and alerts appear only after the agent reports KubeVirt metrics.

## How the metrics are collected

No IBM Cloud Monitoring agent runs inside your VMs. The agent runs on the OpenShift cluster. Each VM runs as a QEMU/KVM process inside a `virt-launcher` pod on a worker node, and KubeVirt exposes per-VM metrics, the `kubevirt_vmi_*` series, from the virtualization layer on that node. The cluster agent scrapes those endpoints. Every figure is therefore the hypervisor's view of the VM, measured from outside.

This has three consequences:

- **You see the VM as a whole, not its processes.** "VM CPU usage" is the CPU that the VM's vCPU threads consume, like watching its QEMU process in `top` on the host. It is scoped by cluster, namespace and VM name, not by node or guest process. To attribute CPU to a process inside the guest, you need tooling installed in the VM.
- **vCPU wait is the main contention signal.** The host cannot see what runs inside the VM, but it can see whether the node starves the VM of CPU. This signal is visible only from the hypervisor.
- **A few metrics depend on the QEMU guest agent.** Available memory and file system use come from `qemu-guest-agent` inside the VM, not from the IBM Cloud Monitoring agent. When it is not running, those panels stay empty and the others keep reporting.

## Step 1: Launch the IBM Cloud Monitoring UI

The dashboards and alerts live in the web UI of the monitoring instance that receives the cluster's metrics.

1. Log in to the [IBM Cloud console](https://cloud.ibm.com/login).
2. From the navigation menu (☰, top left), select **Observability**.
3. In the Observability page, select **Monitoring**.
4. In the list of instances, find the monitoring instance attached to your cluster and click
   **Open dashboard**.

The IBM Cloud Monitoring web UI opens in a new tab. Keep it open for the rest of the tutorial.

---

## Step 2: Open the KubeVirt Virtualization Overview dashboard

This dashboard gives a fleet-level picture: how many VMs are running,
total CPU cores and memory in use, the top consumers, and aggregate network and storage
activity.

1. In the left sidebar, click **Dashboards**.
2. Click **Dashboard Manager**, then open the **Dashboard Library**.
3. Browse (or search) for **KubeVirt Virtualization Overview**.
   - Pre-defined dashboards appear automatically once the required metrics are present, so if
     the agent is reporting you will find it here.
4. Click the dashboard to open it. To keep your own editable copy, use
   **Copy to My Dashboards**, give it a name, and click **Create and Open**.

> **If you don't see the KubeVirt dashboards yet:** they materialize only once the agent is
> actually reporting KubeVirt metrics. On a freshly-installed agent the instance shows a
> *"Connect your data sources to get started"* screen and a Dashboard Library search for
> "Virtualization" returns nothing. Give the agent a few minutes to start scraping, and make
> sure VMs are running.

![KubeVirt Virtualization Overview dashboard](images/dashboard-overview.png)

The dashboard shows:

- Running VM count and total vCPU / memory in use — your capacity at a glance.
- Top CPU and memory consumers — which VMs dominate the cluster right now.
- Aggregate network and storage activity — is the fleet busy, and where.

The scope controls at the top of the dashboard narrow the view by cluster and namespace.

---

## Step 3: Open the OpenShift Virtualization VM Details dashboard

When the overview flags a VM worth investigating, switch to the per-VM deep dive.

1. Back in the **Dashboard Library**, open **OpenShift Virtualization VM Details**.
2. At the top of the dashboard, set the scope to the **cluster**, **namespace**, and **VM**
   you want to inspect.

![OpenShift Virtualization VM Details dashboard](images/dashboard-vm-details.png)

The dashboard is organized into four sections. Each section is a set of VM-level measurements taken from the host, as described in
[How the metrics are collected](#how-the-metrics-are-collected):

| Section | What it shows | Watch for |
|---|---|---|
| **CPU** | CPU usage by type; **vCPU wait and delay** | Sustained vCPU delay = the node is starving this VM of CPU. |
| **Memory** | Memory domain vs. resident vs. available; page faults | Falling available memory; rising page-fault rate. |
| **Network** | Throughput and errors | Error rate climbing as a share of traffic. |
| **Storage** | IOPS, throughput, latency; filesystem usage | High I/O latency; filesystem filling up. |

Together the two dashboards cover roughly thirty per-VM metrics, all enriched with Kubernetes
context so you can slice by cluster, namespace, and VM name.

---

## Step 4: Enable the KubeVirt alerts

The integration adds five alert templates to the **KubeVirt** group in the alerts library,
each with a threshold already defined. None is enabled by default. You turn on the ones that fit your environment.

1. In the left sidebar, open **Alerts**, then click **Library**.
2. In the library search box, type **`KubeVirt`**. The five `[KubeVirt]` templates appear
   under a KubeVirt group, each with its threshold in the subtitle.

   ![KubeVirt alert templates in the alert library](images/alert-library-kubevirt.png)

3. Click **Enable Alert** on the template you want. A **Configure KubeVirt Alerts** dialog
   opens with two things to set — and nothing else:
   - **Scope** — narrow by **cluster**, **namespace**, and **vm** (each defaults to *any*, i.e.
     applies across your whole environment).
   - **Notification channels** — add a channel (email, Slack, PagerDuty, webhook, …) so the
     alert reaches someone.

4. Click **Enable Alert** to confirm. Repeat for each template you want on.

> **Note:** These are curated alerts — the threshold and PromQL are defined and maintained by
> IBM, and are **not** editable from this dialog. You choose the scope and where notifications
> go; IBM owns the query. If you need the alert definitions under version control instead, see
> [Define the alerts as code](#define-the-alerts-as-code).

The five alert templates are:

| Alert | Severity | Fires when |
|---|---|---|
| **[KubeVirt] Virtual Machine Instances Not Running** | High | A VM is marked running but no instance is observed for 5 minutes. |
| **[KubeVirt] High vCPU Wait Time** | Medium | vCPU delay exceeds 0.15 for 5 minutes — CPU contention on the node. |
| **[KubeVirt] Memory Pressure Low Available Memory** | Medium | Available memory is under 15% for 5 minutes. |
| **[KubeVirt] High Network Error Rate** | Medium | Network errors exceed 1% of traffic for 5 minutes. |
| **[KubeVirt] Storage I/O Latency High** | Medium | Average storage I/O latency exceeds 0.1 seconds (100 ms) for 10 minutes. The library subtitle says 50 ms; the stored condition reads 0.1 seconds. |

Each alert is scoped by cluster, namespace and VM, so a notification names the workload that triggered it. Without a notification channel, an enabled alert raises no message.

---

## Step 5: Check that monitoring works

- **Dashboards populate with data.** If a dashboard is empty, the agent may not be reporting
  KubeVirt metrics yet — confirm the monitoring agent pods are running in the `ibm-observe`
  namespace and that VMs are actually running.
- **CPU / vCPU / network / storage panels have data but memory-available or filesystem panels
  are empty.** That points to a missing or stopped `qemu-guest-agent` inside the affected VM —
  see [How the metrics are collected](#how-the-metrics-are-collected).
- **An enabled alert shows "Alert in use"** in the library, and a test condition routes a
  notification to your configured channel.

---

## Define the alerts as code

The UI enable flow is quick, but if you manage monitoring as code — or want the same alerts
applied identically across several instances — you can define equivalents outside the console.
This series ships a starting point in a `kubevirt-alerts` folder, described in [Define IBM Cloud Monitoring KubeVirt alerts as code](kubevirt-alerts/README.md). The folder holds:

- [`kubevirt-alerts.prometheus-rules.yaml`](kubevirt-alerts/kubevirt-alerts.prometheus-rules.yaml) — portable Prometheus alerting rules.
- [`kubevirt-alerts.tf`](kubevirt-alerts/kubevirt-alerts.tf) — Terraform using the Sysdig Monitor provider against the IBM Cloud
  Monitoring regional endpoint.

> **Note:** the curated enable dialog doesn't show the PromQL, so the queries in those files were
> captured by enabling each alert once and reading it back via the Monitoring API — they are IBM's
> exact conditions (see [Define IBM Cloud Monitoring KubeVirt alerts as code](kubevirt-alerts/README.md) for the
> round-trip). With the curated templates IBM maintains the queries; with the files you own the
> definitions and update them when IBM changes a template.

---

## Next steps

To remove the alerts, open **Alerts**, then **Library**, and disable each enabled KubeVirt template. The dashboards read data and need no clean-up.

The [alerts as code](kubevirt-alerts/README.md) page describes how to keep the five alert definitions under version control.

## Where these come from

- [Red Hat OpenShift Virtualization Service overview](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-overview)
- [IBM Cloud Monitoring documentation](https://cloud.ibm.com/docs/monitoring)
- [Alerts library](https://cloud.ibm.com/docs/monitoring?topic=monitoring-alert-library)
- [Provision IBM Cloud Monitoring](https://cloud.ibm.com/catalog/services/cloud-monitoring)
