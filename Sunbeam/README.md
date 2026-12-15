# Transcript: Sunbeam

## Description
A fully automated, scalable Canonical OpenStack environment deployed via project Sunbeam using a Converged cloud architecture on top of the Canonical MAAS bare-metal provider. This Transcript synthesizes a primary MAAS controller, provisions a fleet of LXD virtual machines, enlists and commissions them as bare-metal nodes across MAAS Availability Zones, and executes the Sunbeam cluster bootstrap, deployment, and post-configuration workflows. It serves as a comprehensive reproducer for multi-node Canonical OpenStack reference architectures.

## Architecture Overview
This reproducer implements Canonical OpenStack's Converged reference architecture using Canonical MAAS as the bare-metal provider:

### Cloud Architecture (Converged):
Governance functions are isolated on dedicated Governor nodes, while OpenStack control and data planes are co-hosted on Cloud nodes:
  - MAAS Controller (`maas-1`): Hosts the MAAS region/rack controller, local LXD hypervisor, and the `sunbeam` client CLI used to drive the deployment.
  - Governor Nodes (`juju-controller-*`, `sunbeam-controller-*`): Dedicated machines assigned the `juju-controller` and `sunbeam` roles to handle model orchestration, lifecycle management, and cloud operations.
  - Cloud Nodes (`cloud-*`): Co-host the `control` (Canonical Kubernetes and Charmed OpenStack control plane), `compute` (Nova, QEMU/KVM/Libvirt), `network` (MicroOVN L3 gateway), and `storage` (MicroCeph OSDs backed by raw LXD block volumes) roles.

### Network Architecture & Traffic Segregation:
Uses a two-network bridged topology mapped through MAAS network spaces (`sunspace`):
  - Generic Network (`mbr0` / `maas_cidr`): Carries PXE provisioning, machine management, Juju/Sunbeam orchestration, and MetalLB load-balancer VIP pools for OpenStack Internal and Public APIs.
  - External Network (`nbr0` / `os_neutron_cidr`): Mapped to `physnet1` on all Cloud nodes to provide north-south external connectivity and floating IP routing for tenant instances via MicroOVN.

### High Availability, Availability Zones & Database Scaling:
  - Availability Zones: Nodes are automatically distributed across MAAS Availability Zones (`AZ1` through `AZn`) matching their replica index.
  - High Availability (HA): Setting `juju_ha`, `sunbeam_ha`, and `cloud_ha` to `3` or higher achieves full control-plane, storage (Ceph), and network HA across failure domains.
  - Control-Plane Database (`os_multi_mysql`): Supports both a `single` shared MySQL service for smaller footprints and `multi` (one dedicated MySQL service per OpenStack service) for larger multi-node deployments, scaling automatically for HA as Cloud nodes are added.

### Provisioning Pipeline
Virtual machines are created via the LXD API, enlisted and commissioned in MAAS using LXD power drivers, and tagged with their corresponding Sunbeam roles (`juju-controller`, `sunbeam`, `control`, `compute`, `storage`, `network`) before `12-sunbeam-bootstrap` and `13-sunbeam-deploy` generate the manifest and build the cluster.

## Additional Features
This Transcript supports enabling optional Sunbeam features during step `15-sunbeam-addons`. Addons are ordered bottom-up so prerequisites are pre-staged cleanly without triggering hidden Sunbeam Terraform cascades (for example, `os_add_amphora` automatically activates `os_add_tls`, `os_add_octavia`, `os_add_barbican`, and `os_add_vault`, while `os_add_maintenance` activates `os_add_watcher` and `os_add_telemetry`).

| Addon Variable | Sunbeam Feature | Description & Sizing Notes |
| :--- | :--- | :--- |
| `os_add_vault` | vault | Deploys HashiCorp Vault for secret storage and certificate management. Automatically initializes, unseals, and authorizes the charm |
| `os_add_tls` | tls | Enables TLS encryption on public, internal, and RGW endpoints. Uses Vault as an intermediate CA if `os_add_vault` is enabled; otherwise falls back to self-signed certificates |
| `os_add_barbican` | secrets | Deploys OpenStack Barbican for key and secret management. Automatically enables `os_add_vault` |
| `os_add_octavia` | loadbalancer | Deploys OpenStack Octavia (OVN provider by default) for Load Balancer as a Service (LBaaS). Automatically enables `os_add_barbican` and `os_add_vault` |
| `os_add_amphora` | loadbalancer (Amphora backend) | Enables the Octavia Amphora provider along with MicroOVN SDN feature gates and automated Amphora certificate signing. Automatically enables `os_add_octavia`, `os_add_tls`, `os_add_barbican`, and `os_add_vault` |
| `os_add_magnum` | caas | Deploys OpenStack Magnum for Container Infrastructure Management (Kubernetes clusters). Automatically enables `os_add_octavia`, `os_add_barbican`, and `os_add_vault` |
| `os_add_telemetry` | telemetry | Deploys the OpenStack Telemetry and metering stack (Ceilometer, Gnocchi, Aodh, and OpenStack Exporter) |
| `os_add_watcher` | resource-optimization | Deploys OpenStack Watcher for cluster resource optimization and workload rebalancing. Automatically enables `os_add_telemetry` |
| `os_add_maintenance` | maintenance | Enables host maintenance mode capabilities (enables the `feature.maintenance` snap gate). Automatically enables `os_add_watcher` and `os_add_telemetry`. *Note:* Live host draining requires `cloud_ha >= 2` |
| `os_add_masakari` | instance-recovery | Deploys OpenStack Masakari for automated compute instance high availability and recovery. *Note:* Functional VM evacuation requires `cloud_ha >= 2` (`>= 3` for full quorum) |
| `os_add_heat` | orchestration | Deploys OpenStack Heat for template-based cloud orchestration |
| `os_add_designate` | dns | Deploys OpenStack Designate for DNS as a Service, configured with `ns1.<tld>.` |
| `os_add_manila` | shared-filesystem | Deploys OpenStack Manila for Shared File Systems as a Service (enables the `feature.shared-filesystem` snap gate) |
| `os_add_ldap` | ldap | Enables external LDAP authentication integration for Keystone |
| `os_add_images` | images-sync | Enables automated Glance cloud image synchronization into MicroCeph |
| `os_add_tempest` | validation | Deploys OpenStack Tempest for automated cloud validation and RefStack testing |
| `os_add_cos` | observability embedded | Deploys the embedded Canonical Observability Stack (Prometheus, Loki, Grafana, Alertmanager, and Traefik). Automatically enables `os_add_telemetry`. **Sizing requirement:** Allocate `>= 150GiB` on `cloud_disk` per cloud node |

## Requirements
To successfully synthesize this environment, your host machine must meet the following minimum specifications using the *default* topology.
- CPU: 22 cores
- RAM: 60 GiB
- Disk: 290 GiB
- Network: Outbound internet access for LXD image downloads, MAAS image synchronization, and Sunbeam snap installations

## Usage
Deploy this Transcript using the `se-polymerase` orchestrator. The orchestrator isolates all generated files into a dedicated `[DEPLOY_ID]` directory and automatically handles headless background execution.

Accept all default variables and let `synth` auto-generate a deployment ID:
```bash
./synth Sunbeam/sunbeam.yaml -y
```

Deploy using deb MAAS, prompt for all variables interactively, and assign a specific case number as the deployment ID:
```bash
./synth Sunbeam/sunbeam.yaml -d 00426900
```

Deploy bypassing prompts by passing a pre-generated configuration file from a previous run:
```bash
./synth Sunbeam/sunbeam.yaml -yc Sunbeam/00426900/config-sunbeam-00426900.yaml
```

Deploy using a custom Sunbeam manifest file to override the default cloud generation (it is the user's responsibility to ensure the manifest is valid and that any endpoint hostnames match `os_*_api_hostname` / `tld` for MAAS DNS registration - not recommended):
```bash
./synth Sunbeam/sunbeam.yaml -m custom-manifest.yaml
```

### Configuration Files and "Dry Runs"
Every time you execute `synth` interactively, it automatically records your answers and generates a reusable YAML configuration file (e.g., `config-[PROJECT].yaml`). You can pass this file to the `-c` flag in future runs to perfectly replicate a specific environment without having to manually answer the prompts again. Removing or commenting out (`#`) a key falls back to `sunbeam.yaml` defaults, while setting a value to `""` (or typing `""` at an interactive prompt) explicitly clears optional fields such as `tld` or the `os_*_api_hostname` endpoints (skipping MAAS DNS registration to use direct MetalLB VIPs when TLS is disabled, or reverting to default hostnames when `os_add_tls` is enabled).

#### How to perform a "Dry Run" (Generate a config without deploying):
If you want to build a configuration file to review, share, or edit *before* actually spinning up any resources, you can use `synth` as a configuration generator:

1. Run `synth` interactively (do **not** use the `-y` flag):
   ```bash
   ./synth Sunbeam/sunbeam.yaml
   ```
2. Answer all the prompts to configure your environment.
3. At the final resource confirmation prompt (`Proceed with deployment using these resources and networks? [y/N]:`), answer `n` to abort.
4. The script will catch the abort and ask: `Keep generated config file 'config-[PROJECT].yaml' for your next run? [y/N]:`. Answer `y`.

You now have a fully populated configuration file inside the generated deployment directory that you can safely tweak and deploy later using:
```bash
./synth Sunbeam/sunbeam.yaml -y -c Sunbeam/[DEPLOY_ID]/config-[PROJECT].yaml
```

## Access and Cleanup
Because the deployment is executed in the background, you can detach your terminal at any time. Check active labs with `./synth list` and monitor live progress using the lab's numeric ID or deploy ID:
```bash
./synth monitor 00426900
```

Once the payload finishes executing, `synth` will automatically drop you into an SSH shell connected to the primary MAAS controller. You can reconnect at any time using:
```bash
./synth shell 00426900
```

View all SSH tunneling commands, dashboard URLs, and credentials stored in `access-[PROJECT].txt`:
```bash
./synth info 00426900
```

OpenStack credentials are automatically generated in your user directory. The `admin-openrc` file is automatically sourced at login. You can interact with the OpenStack CLI and manage the newly deployed cloud:
```bash
openstack server list
```
Note: If `os_run_demo` is enabled, a `demo-openrc` file will also be available for testing isolated tenant workflows.

To completely wipe this environment and release its resources (pass `-a` / `--all` to also remove the saved configuration file):
```bash
./synth destroy 00426900
```

## Modular Execution and Recovery
To make debugging and recovery effortless, the entire cloud-init deployment pipeline is broken down into discrete, numbered executable scripts located in `/usr/local/bin/` on the primary MAAS controller (all generated helper and pipeline scripts are fully ShellCheck-compliant).

If a specific phase of the deployment fails or times out, you do not need to destroy the environment and start over. Simply SSH into the primary controller and execute the failed step manually to retry it. Every script automatically escalates privileges and sources the `/etc/repro-env` state file, ensuring it has all the correct environment variables and dynamically calculated IPs needed to resume the deployment exactly where it left off.

| Script | Description |
| :--- | :--- |
| `00-generate-env` | Initializes the persistent state file `/etc/repro-env` and calculates dynamic IP allocations |
| `01-verify-deps` | Installs and verifies core dependencies like LXD, MAAS, and Sunbeam |
| `02-maas-init` | Configures the database, initializes MAAS, and creates the admin user |
| `03-maas-networking` | Configures subnets, DHCP ranges, VLANs, and DNS settings in MAAS |
| `04-maas-images` | Triggers and monitors the synchronization of required OS boot images |
| `05-lxd-setup` | Establishes certificate trust between MAAS and the LXD provider |
| `06-vm-creation` | Provisions the virtual machines and attaches custom storage/network devices |
| `07-maas-enlist` | Boots the machines and monitors their automatic enlistment into MAAS |
| `08-maas-configure` | Assigns availability zones, hostnames, and LXD power controls |
| `09-maas-commission` | Triggers the commissioning phase and waits for hardware discovery |
| `10-maas-tagging` | Applies hardware tags, configures storage layouts, and tags interfaces |
| `11-sunbeam-prep` | Prepares the nodes, adds the MAAS provider, and validates the space |
| `12-sunbeam-bootstrap` | Generates the deployment manifest and bootstraps the Juju controller |
| `13-sunbeam-deploy` | Executes the main Sunbeam cluster deployment for the OpenStack services |
| `14-sunbeam-configure` | Runs post-deployment cloud configuration and generates user credentials |
| `15-sunbeam-addons` | Activates and configures all requested optional addons (Vault, Octavia, etc.) |

### Why is this useful?

If a deployment fails at step `12` due to a transient network error or misconfiguration, you **do not** need to destroy the lab and start over. Connect to the primary machine with `./synth shell <id>` (which automatically falls back to `lxc shell` if SSH is not up yet) and re-run the specific script:

```bash
ubuntu@maas-1:~$ 12-sunbeam-bootstrap
```

## Variables
When launching this Transcript, `synth` will parse the payload and optionally prompt for the following configuration values.

| Variable | Default Value | Description |
| :--- | :--- | :--- |
| update_n_upgrade | True | Auto Update & Upgrade base packages |
| max_retries | 2 | Maximum retry attempts on Sunbeam Terraform deployment timeouts |
| vm_image | ubuntu:24.04 | Base operating system image for the primary MAAS controller |
| sys_user | ubuntu | Default system user for SSH access |
| password | ubuntu | Password for the default system user |
| pro_token | None | Optional Ubuntu Pro token for extended packages |
| hostname | None | Custom hostname for the MAAS controller |
| tld | sunbeam | Top Level Domain for the MAAS environment |
| timezone | America/New_York | System timezone |
| lxd_channel | 5.21/stable | Snap channel for the LXD installation |
| maas_channel | 3.7/stable | Snap channel for the MAAS installation |
| sunbeam_channel | 2024.1/stable | Snap channel for the Sunbeam installation |
| sunbeam_revision | None | Optional specific snap revision for Sunbeam |
| lxd_pool | default | Target LXD storage pool for the deployment |
| maas_user | admin | Web UI and API admin username for MAAS |
| maas_password | admin | Web UI and API admin password for MAAS |
| maas_email | admin@email.com | Admin email address for MAAS |
| maas_images | noble | Space separated list of Ubuntu releases to sync |
| maas_space | sunspace | Logical network space name mapped in MAAS and Sunbeam |
| maas_dns | 8.8.8.8 | Upstream DNS forwarder for the MAAS network |
| maas_bridge | mbr0 | Name of the primary MAAS network bridge |
| maas_cidr | 10.10.0.0/22 | Subnet CIDR for the MAAS network |
| maas_ip_count | 30 | Number of IPs to reserve for the MAAS dynamic DHCP pool |
| os_deployment | sunbeam | Internal logical name for the Sunbeam deployment |
| os_multi_mysql | False | Enable dedicated MySQL cluster per OpenStack service control-plane database topology |
| os_run_demo | True | Run the Sunbeam demo user setup |
| os_neutron_bridge | nbr0 | Name of the dedicated Neutron network bridge |
| os_neutron_cidr | 10.20.0.0/22 | Subnet CIDR for the OpenStack provider network |
| os_pub_api_ip_count | 50 | Number of IPs to reserve for the OpenStack Public API |
| os_int_api_ip_count | 50 | Number of IPs to reserve for the OpenStack Internal API |
| os_pub_api_hostname | public | OpenStack Public API Hostname |
| os_int_api_hostname | internal | OpenStack Internal API Hostname |
| os_rgw_api_hostname | rgw | OpenStack RGW API Hostname |
| os_add_vault | False | Enable Vault |
| os_add_tls | False | Enable TLS Endpoints |
| os_add_barbican | False | Enable Barbican |
| os_add_octavia | False | Enable Octavia |
| os_add_amphora | False | Enable Octavia Amphora |
| os_add_magnum | False | Enable Magnum |
| os_add_telemetry | False | Enable Ceilometer/Aodh |
| os_add_watcher | False | Enable Watcher |
| os_add_maintenance | False | Enable Maintenance Mode |
| os_add_masakari | False | Enable Masakari |
| os_add_heat | False | Enable Heat |
| os_add_designate | False | Enable Designate |
| os_add_manila | False | Enable Manila |
| os_add_ldap | False | Enable LDAP |
| os_add_images | False | Enable Images Sync |
| os_add_tempest | False | Enable Tempest |
| os_add_cos | False | Enable Observability Stack |
| maas_cpu | 4 | CPU cores allocated to the MAAS controller |
| maas_ram | 8GiB | RAM allocated to the MAAS controller |
| maas_disk | 30GiB | Root disk size for the MAAS controller |
| juju_ha | 1 | Number of dedicated Governor nodes (`juju-controller` role) to provision (`>= 3` for HA) |
| juju_cpu | 3 | CPU cores allocated to each Juju controller |
| juju_ram | 6GiB | RAM allocated to each Juju controller |
| juju_disk | 30GiB | Root disk size for each Juju controller |
| sunbeam_ha | 1 | Number of dedicated Governor nodes (`sunbeam` operational role) to provision (`>= 3` for HA) |
| sunbeam_cpu | 3 | CPU cores allocated to each Sunbeam controller |
| sunbeam_ram | 6GiB | RAM allocated to each Sunbeam controller |
| sunbeam_disk | 30GiB | Root disk size for each Sunbeam controller |
| cloud_ha | 1 | Number of Converged Cloud nodes (`control`, `compute`, `network`, and `storage` roles) to provision (`>= 3` for full control-plane and data-plane HA) |
| cloud_cpu | 12 | CPU cores allocated to each cloud compute node |
| cloud_ram | 40GiB | RAM allocated to each cloud compute node |
| cloud_disk | 100GiB | Root disk size for each cloud compute node |
| cloud_osd_disk | 50GiB | Size of each attached Ceph OSD volume |
| cloud_osd_count | 2 | Number of Ceph OSD volumes to attach per cloud compute node |

## Testflinger Machine Templates
Pre-configured YAML templates for Canonical Testflinger bare-metal machines are stored in `Sunbeam/templates/`. Each template file matches the exact name of its target Testflinger host (e.g., `hoodin.yaml` for `hoodin`) and is sized to fit that machine's hardware envelope.

### Standard Addon Baseline & Sizing Guidelines

Default Addon Profile
- **Enabled Baseline:**<br>
  Every machine template enables `Vault`, `TLS`, `Barbican`, `Octavia` (OVN), `Masakari`, and `Tempest` (`"True"`) out of the box to provide a production-representative cloud without the deployment time overhead of the full 17-addon suite.
- **On-Demand Addons:**<br>
  `Amphora`, `Magnum`, `Telemetry`, `Watcher`, `Maintenance`, `Heat`, `Designate`, `Manila`, `LDAP`, `Images Sync`, and `COS` default to `"False"` and can be toggled to `"True"` whenever a specific reproducer needs them.

Host Sizing & Topology Constraints
- **Embedded COS (`os_add_cos`):**<br>
  Requires at least `150 GiB` on `cloud_disk` per Cloud node for Prometheus, Loki, and container image storage. Templates configured with `100 GiB` cloud root disks (`tadrock`, `aitken`, `oogtar`, `tabuu`) do not support embedded COS out of the box.
- **Full-Suite Memory Headroom:**<br>
  Any non-COS addon can be enabled individually on every template. Hosts with `125–126 GiB` total RAM (`aitken`, `oogtar`, `megatron`, `optimusprime`) allocate `32 GiB` RAM per Cloud node, which supports the baseline plus targeted extra addons (including COS on `megatron` and `optimusprime`), whereas enabling all 17 addons simultaneously requires `48–64 GiB` per Cloud node.
- **Multi-Node & Nested Workload Limits:**<br>
  `Masakari`, `Watcher`, and `Maintenance` deploy cleanly on single-node `tadrock` (`1x` Cloud node), though live VM evacuation and host draining require `2` or more compute nodes. Actively provisioning `Amphora` load balancers or `Magnum` clusters also spawns nested Nova VMs that draw from remaining `cloud_cpu` and `cloud_ram`.

### Host Capacity & Sizing Notes

| Machine | CPU | RAM | Disk | Template Footprint | Max Addon Headroom & Sizing Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `tadrock` | 16 | 62&nbsp;GiB | ~783&nbsp;GiB | 16&nbsp;Cores<br>62&nbsp;GiB&nbsp;RAM<br>240&nbsp;GiB&nbsp;Disk | **No COS (single-node):** `100 GiB` cloud root disk excludes COS; supports all other addons individually, though `1x` cloud node cannot evacuate/drain VMs across hypervisors and `16` cores limit nested guest VMs |
| `aitken` | 96 | 126&nbsp;GiB | ~822&nbsp;GiB | 48&nbsp;Cores<br>112&nbsp;GiB&nbsp;RAM<br>640&nbsp;GiB&nbsp;Disk | **No COS (targeted addons):** `100 GiB` cloud root disks exclude COS; `32 GiB` RAM per cloud node supports targeted extra addons, but lacks RAM headroom for all 16 non-COS addons at once |
| `oogtar` | 256 | 126&nbsp;GiB | ~894&nbsp;GiB | 90&nbsp;Cores<br>112&nbsp;GiB&nbsp;RAM<br>700&nbsp;GiB&nbsp;Disk | **No COS (targeted addons):** `100 GiB` cloud root disks (~894 GiB host disk) exclude COS without shrinking OSDs; `32 GiB` cloud node RAM supports targeted extra addons |
| `tabuu` | 32 | 251&nbsp;GiB | ~823&nbsp;GiB | 30&nbsp;Cores<br>216&nbsp;GiB&nbsp;RAM<br>700&nbsp;GiB&nbsp;Disk | **No COS (up to 16/17 addons):** `64 GiB` RAM per cloud node supports all non-COS addons simultaneously, but `100 GiB` cloud root disks exclude COS and `8` cores per cloud node slow hook execution under full load |
| `megatron` | 128 | 125&nbsp;GiB | ~3330&nbsp;GiB | 78&nbsp;Cores<br>112&nbsp;GiB&nbsp;RAM<br>1630&nbsp;GiB&nbsp;Disk | **COS-capable (targeted addons + COS):** ~3.3 TB disk and `200 GiB` cloud root disks support COS + Telemetry or targeted extra addons, but `32 GiB` cloud node RAM cannot run all 17 addons simultaneously |
| `optimusprime` | 144 | 126&nbsp;GiB | ~3519&nbsp;GiB | 90&nbsp;Cores<br>112&nbsp;GiB&nbsp;RAM<br>1630&nbsp;GiB&nbsp;Disk | **COS-capable (targeted addons + COS):** ~3.5 TB disk and `200 GiB` cloud root disks support COS + Telemetry or targeted extra addons, but `32 GiB` cloud node RAM cannot run all 17 addons simultaneously |
| `hoodin` | 384 | 250&nbsp;GiB | ~1378&nbsp;GiB | 122&nbsp;Cores<br>224&nbsp;GiB&nbsp;RAM<br>1120&nbsp;GiB&nbsp;Disk | **Full suite capable (17/17, incl. COS):** High core count, `60 GiB` cloud node RAM, and `200 GiB` cloud root disks support full HA controllers and all 17 addons simultaneously |
| `rockman` | 128 | 503&nbsp;GiB | ~1380&nbsp;GiB | 88&nbsp;Cores<br>252&nbsp;GiB&nbsp;RAM<br>990&nbsp;GiB&nbsp;Disk | **Full suite capable (17/17, incl. COS):** `503 GiB` host RAM and `200 GiB` cloud root disks support full HA controllers and all 17 addons simultaneously |
| `buzzar` | 104 | 378&nbsp;GiB | ~2773&nbsp;GiB | 95&nbsp;Cores<br>236&nbsp;GiB&nbsp;RAM<br>2320&nbsp;GiB&nbsp;Disk | **Full suite capable (17/17, incl. COS):** High RAM and ~2.77 TB disk support full HA controllers, `500 GiB` cloud root disks, and all 17 addons simultaneously |
| `doubletusk` | 72 | 378&nbsp;GiB | ~878&nbsp;GiB | 64&nbsp;Cores<br>252&nbsp;GiB&nbsp;RAM<br>750&nbsp;GiB&nbsp;Disk | **Full suite capable (17/17, incl. COS):** `64 GiB` cloud node RAM and `150 GiB` cloud root disks support full HA controllers and all 17 addons; uses `1x 50 GiB` OSD per node to fit ~878 GiB host disk |
| `gears` | 64 | 252&nbsp;GiB | ~1758&nbsp;GiB | 58&nbsp;Cores<br>204&nbsp;GiB&nbsp;RAM<br>1314&nbsp;GiB&nbsp;Disk | **Full suite capable (17/17, incl. COS):** ~1.75 TB disk, `48 GiB` cloud node RAM, and `200 GiB` cloud root disks support full HA controllers, `3x` OSDs per node, and all 17 addons simultaneously |

### Template Topology & Setup Matrix

All machine templates below pre-enable the standard baseline (`Vault`, `TLS`, `Barbican`, `Octavia`, `Masakari`, `Tempest`):

| Template | MAAS | Juju | Sunbeam | Cloud Nodes | OSDs / Node | COS Ready |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `tadrock.yaml` | **1x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **1x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **1x**<br>2&nbsp;Cores<br>6&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **1x**<br>10&nbsp;Cores<br>40&nbsp;GiB&nbsp;RAM<br>100&nbsp;GiB&nbsp;Disk | **1x**<br>50&nbsp;GiB | No (`100 GiB` root) |
| `aitken.yaml` | **1x**<br>4&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **1x**<br>4&nbsp;Cores<br>4&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **1x**<br>4&nbsp;Cores<br>4&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>12&nbsp;Cores<br>32&nbsp;GiB&nbsp;RAM<br>100&nbsp;GiB&nbsp;Disk | **2x**<br>40&nbsp;GiB | No (`100 GiB` root) |
| `oogtar.yaml` | **1x**<br>8&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **1x**<br>8&nbsp;Cores<br>4&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **1x**<br>8&nbsp;Cores<br>4&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>22&nbsp;Cores<br>32&nbsp;GiB&nbsp;RAM<br>100&nbsp;GiB&nbsp;Disk | **2x**<br>50&nbsp;GiB | No (`100 GiB` root) |
| `tabuu.yaml` | **1x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **1x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **1x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>8&nbsp;Cores<br>64&nbsp;GiB&nbsp;RAM<br>100&nbsp;GiB&nbsp;Disk | **2x**<br>50&nbsp;GiB | No (`100 GiB` root) |
| `megatron.yaml` | **1x**<br>6&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>50&nbsp;GiB&nbsp;Disk | **1x**<br>6&nbsp;Cores<br>4&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **1x**<br>6&nbsp;Cores<br>4&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **3x**<br>20&nbsp;Cores<br>32&nbsp;GiB&nbsp;RAM<br>200&nbsp;GiB&nbsp;Disk | **6x**<br>50&nbsp;GiB | Yes (`200 GiB` root) |
| `optimusprime.yaml` | **1x**<br>8&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>50&nbsp;GiB&nbsp;Disk | **1x**<br>8&nbsp;Cores<br>4&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **1x**<br>8&nbsp;Cores<br>4&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **3x**<br>22&nbsp;Cores<br>32&nbsp;GiB&nbsp;RAM<br>200&nbsp;GiB&nbsp;Disk | **6x**<br>50&nbsp;GiB | Yes (`200 GiB` root) |
| `hoodin.yaml` | **1x**<br>8&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **3x**<br>8&nbsp;Cores<br>6&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>8&nbsp;Cores<br>6&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>22&nbsp;Cores<br>60&nbsp;GiB&nbsp;RAM<br>200&nbsp;GiB&nbsp;Disk | **2x**<br>50&nbsp;GiB | Yes (`200 GiB` root) |
| `rockman.yaml` | **1x**<br>4&nbsp;Cores<br>12&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>4&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>20&nbsp;GiB&nbsp;Disk | **3x**<br>4&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>20&nbsp;GiB&nbsp;Disk | **3x**<br>20&nbsp;Cores<br>64&nbsp;GiB&nbsp;RAM<br>200&nbsp;GiB&nbsp;Disk | **1x**<br>80&nbsp;GiB | Yes (`200 GiB` root) |
| `buzzar.yaml` | **1x**<br>5&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>40&nbsp;GiB&nbsp;Disk | **3x**<br>5&nbsp;Cores<br>6&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>5&nbsp;Cores<br>6&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>20&nbsp;Cores<br>64&nbsp;GiB&nbsp;RAM<br>500&nbsp;GiB&nbsp;Disk | **2x**<br>100&nbsp;GiB | Yes (`500 GiB` root) |
| `doubletusk.yaml` | **1x**<br>4&nbsp;Cores<br>12&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>20&nbsp;GiB&nbsp;Disk | **3x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>20&nbsp;GiB&nbsp;Disk | **3x**<br>16&nbsp;Cores<br>64&nbsp;GiB&nbsp;RAM<br>150&nbsp;GiB&nbsp;Disk | **1x**<br>50&nbsp;GiB | Yes (`150 GiB` root) |
| `gears.yaml` | **1x**<br>4&nbsp;Cores<br>12&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>2&nbsp;Cores<br>8&nbsp;GiB&nbsp;RAM<br>30&nbsp;GiB&nbsp;Disk | **3x**<br>14&nbsp;Cores<br>48&nbsp;GiB&nbsp;RAM<br>200&nbsp;GiB&nbsp;Disk | **3x**<br>56&nbsp;GiB | Yes (`200 GiB` root) |

To deploy directly on a matching Testflinger machine using its template:
```bash
./synth Sunbeam/sunbeam.yaml -c Sunbeam/templates/hoodin.yaml
```
*(Note: `Sunbeam/templates/defaults.yaml` is also available as a default-values baseline if you want to build a custom configuration from scratch.)*

