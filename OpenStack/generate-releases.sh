#!/bin/bash

set -euo pipefail

OUTPUT_DIR="./templates"
mkdir -p "$OUTPUT_DIR"

# ==============================================================================================================
#   Single Release Matrix (Columns visually grouped with '|')
#   
#   HOST                | MAAS       | JUJU              | OPENSTACK
#   maas vm        lxd  | maas image | juju base         | release   ceph     ovn    mysql rabbit vault
# ==============================================================================================================
RELEASES=(
    # Ubuntu 20.04 (Focal)
    "ubuntu:24.04  5.21 | 3.7  focal | 2.9  ubuntu@20.04 | ussuri    octopus  22.03  8.0   3.8    1.7"
    "ubuntu:24.04  5.21 | 3.7  focal | 2.9  ubuntu@20.04 | victoria  octopus  22.03  8.0   3.8    1.7"
    "ubuntu:24.04  5.21 | 3.7  focal | 2.9  ubuntu@20.04 | wallaby   pacific  22.03  8.0   3.8    1.7"
    "ubuntu:24.04  5.21 | 3.7  focal | 2.9  ubuntu@20.04 | xena      pacific  22.03  8.0   3.8    1.7"
    "ubuntu:24.04  5.21 | 3.7  focal | 2.9  ubuntu@20.04 | yoga      quincy   22.03  8.0   3.8    1.7"
    
    # Ubuntu 22.04 (Jammy)
    "ubuntu:24.04  5.21 | 3.7  jammy | 3.6  ubuntu@22.04 | yoga      quincy   22.03  8.0   3.9    1.8"
    "ubuntu:24.04  5.21 | 3.7  jammy | 3.6  ubuntu@22.04 | zed       quincy   22.09  8.0   3.9    1.8"
    "ubuntu:24.04  5.21 | 3.7  jammy | 3.6  ubuntu@22.04 | 2023.1    quincy   23.03  8.0   3.9    1.8"
    "ubuntu:24.04  5.21 | 3.7  jammy | 3.6  ubuntu@22.04 | 2023.2    reef     23.09  8.0   3.9    1.8"
    "ubuntu:24.04  5.21 | 3.7  jammy | 3.6  ubuntu@22.04 | 2024.1    squid    24.03  8.0   3.9    1.8"
    
    # Ubuntu 24.04 (Noble)
    "ubuntu:24.04  5.21 | 3.7  noble | 3.6  ubuntu@24.04 | 2024.1    squid    24.03  8.0   3.12   1.8"
)

echo "Generating Charmed OpenStack release configs in '$OUTPUT_DIR'..."

for entry in "${RELEASES[@]}"; do
    read -r \
        vm_image lxd_track \
        maas_track ubuntu_series \
        juju_track juju_base \
        o7k_release ceph_track ovn_track mysql_track rabbit_track vault_track \
        <<< "${entry//|/}"
    
    repro_slug="${ubuntu_series}-${o7k_release}"
    output_file="${OUTPUT_DIR}/${repro_slug}.yaml"
    echo "  -> Generating '$output_file'"
    
    cat <<EOF > "$output_file"
# ==========================================
# Polymerase Charmed OpenStack Release Preset
# Series: ${ubuntu_series} (${juju_base#ubuntu@}) | OpenStack: ${o7k_release}
# ==========================================
# Usage:
#   Unattended:  ./synth OpenStack/openstack.yaml -y -c ${output_file}
#   Interactive: ./synth OpenStack/openstack.yaml -c ${output_file}
#
# All omitted settings automatically inherit defaults from openstack.yaml.
# ==========================================

repro_name: "${repro_slug}"
vm_image: "${vm_image}"
lxd_channel: "${lxd_track}/stable"
maas_channel: "${maas_track}/stable"
maas_images: "${ubuntu_series}"
juju_channel: "${juju_track}/stable"
juju_base: "${juju_base}"
openstack_channel: "${o7k_release}/stable"
os_base_flavor: "${ubuntu_series}"
ceph_channel: "${ceph_track}/stable"
ovn_channel: "${ovn_track}/stable"
mysql_channel: "${mysql_track}/stable"
rabbitmq_channel: "${rabbit_track}/stable"
vault_channel: "${vault_track}/stable"

EOF
done

echo "Done! Generated ${#RELEASES[@]} release config presets."
