#!/bin/bash

set -euo pipefail

OUTPUT_DIR="./templates"
mkdir -p "$OUTPUT_DIR"

# Matrix format: "UBUNTU_OS OS_VER OS_RELEASE CEPH OVN MYSQL RABBITMQ VAULT"
RELEASES=(
    "focal 20.04 ussuri octopus 22.03 8.0 3.8 1.7"
    "focal 20.04 victoria octopus 22.03 8.0 3.8 1.7"
    "focal 20.04 wallaby pacific 22.03 8.0 3.8 1.7"
    "focal 20.04 xena pacific 22.03 8.0 3.8 1.7"
    "focal 20.04 yoga quincy 22.03 8.0 3.8 1.7"
    "jammy 22.04 yoga quincy 22.03 8.0 3.9 1.8"
    "jammy 22.04 zed quincy 22.09 8.0 3.9 1.8"
    "jammy 22.04 2023.1 quincy 23.03 8.0 3.9 1.8"
    "jammy 22.04 2023.2 reef 23.09 8.0 3.9 1.8"
    "jammy 22.04 2024.1 squid 24.03 8.0 3.9 1.8"
    "noble 24.04 2024.1 squid 24.03 8.0 3.12 1.8"
)

echo "Generating Charmed OpenStack release configs in '$OUTPUT_DIR'..."

for entry in "${RELEASES[@]}"; do
    read -r ubuntu_os os_ver os_release ceph ovn mysql rabbit vault <<< "$entry"

    repro_slug="${ubuntu_os}-${os_release}"
    output_file="${OUTPUT_DIR}/${repro_slug}.yaml"
    echo "  -> Generating '$output_file'"

    cat <<EOF > "$output_file"
# ==========================================
# Polymerase Charmed OpenStack Release Preset
# Release: ${ubuntu_os} (${os_ver}) - OpenStack ${os_release}
# ==========================================
# Usage:
#   Unattended:  ./synth OpenStack/openstack.yaml -y -c ${output_file}
#   Interactive: ./synth OpenStack/openstack.yaml -c ${output_file}
#
# All omitted settings automatically inherit defaults from openstack.yaml.
# ==========================================

repro_name: "${repro_slug}"
openstack_channel: "${os_release}/stable"
ceph_channel: "${ceph}/stable"
ovn_channel: "${ovn}/stable"
mysql_channel: "${mysql}/stable"
rabbitmq_channel: "${rabbit}/stable"
vault_channel: "${vault}/stable"
maas_images: "${ubuntu_os}"
os_base_flavor: "${ubuntu_os}"
juju_base: "ubuntu@${os_ver}"
EOF
done

echo "Done! Generated ${#RELEASES[@]} release config presets."
