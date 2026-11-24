#!/bin/ash

echo "#====================================================================================================#"
echo "# Edit this script and change the values below before running.                                       #"
echo "# AmneziaWG 3.1 OpenWrt automated server & peer setup script.                                        #"
echo "#                                                                                                    #"
echo "# Enforced AWG 3.1 settings:                                                                         #"
echo "# - RandomTrailers = on (always enabled in UCI and peer configs)                                     #"
echo "# - DisableCookies = on (always enabled in UCI and peer configs)                                     #"
echo "#                                                                                                    #"
echo "# Parameter rules:                                                                                   #"
echo "# - HeaderProtectionKey: 32-byte base64 key (leave empty to auto-generate with 'awg genkey').        #"
echo "# - S1..S4: Must be equal and >= 12 (required for HeaderProtectionKey + RandomTrailers = on).        #"
echo "# - H1..H4: Keep defaults 1, 2, 3, 4 when HeaderProtectionKey is enabled.                            #"
echo "#====================================================================================================#"
sleep 4

# ======================================
# AmneziaWG 3.1 Parameters
# ======================================
# Junk packets
export JC="4"
export JMIN="10"
export JMAX="50"

# Padding prefixes (must be equal and >= 12)
export S1="12"
export S2="12"
export S3="12"
export S4="12"

# Message type headers (keep 1..4 when HeaderProtectionKey is enabled)
export H1="1"
export H2="2"
export H3="3"
export H4="4"

# Optional CPS signature packets (leave empty to omit)
export I1=""
export I2=""
export I3=""
export I4=""
export I5=""

# AWG 3.0 / 3.1 Header Protection & Padding
# Leave HEADER_PROTECTION_KEY empty to auto-generate a fresh key with 'awg genkey',
# or paste an existing 32-byte base64 key to reuse it.
export HEADER_PROTECTION_KEY=""
export CONTENT_PADDING_ADDITION=""

# AWG 3.0 / 3.1 Randomized Timers (single integer or "min-max" range)
export REKEY_AFTER_TIME="100-120"
export REKEY_TIMEOUT="3-7"
export REJECT_AFTER_TIME="150-180"
export KEEPALIVE_TIMEOUT="5-15"
export MAX_HANDSHAKE_ATTEMPTS="15-20"

# ======================================
# Network & Peer Variables
# ======================================
export LAN="lan"
export interface="10.8.1"
export DDNS="website.ddns.com"
export MTU="1280"
export peer_ID="1" # The ID number to start from
export peer_IP="2" # The host IP octet to start from (server uses .1)
export AWG_${LAN}_server_port="39908"
export AWG_${LAN}_server_IP="${interface}.1"
export AWG_${LAN}_server_firewall_zone="${LAN}"
export quantity="4" # Number of peers to create
export user_1="Alpha"
export user_2="Bravo"
export user_3="Charlie"
export user_4="Delta"

# ======================================
# Helper Functions
# ======================================
uci_set_if_set() {
	[ -n "$2" ] && uci set "$1=$2"
}

conf_line_if_set() {
	[ -n "$2" ] && printf '%s = %s\n' "$1" "$2"
}

clear
echo "======================================"
echo "|   Automated AmneziaWG 3.1 Script   |"
echo "|        Named Peers with IDs        |"
echo "======================================"

# Restrict permissions on newly created keys and configs
umask 077

# Validate AWG 3.1 padding constraints
echo -n "Validating AmneziaWG 3.1 parameters... "
for s_val in "${S1}" "${S2}" "${S3}" "${S4}"; do
	if ! [ "${s_val}" -ge 12 ] 2>/dev/null; then
		echo ""
		echo "Error: S1, S2, S3, and S4 must each be an integer >= 12." >&2
		exit 1
	fi
done

if [ "${S1}" != "${S2}" ] || [ "${S1}" != "${S3}" ] || [ "${S1}" != "${S4}" ]; then
	echo ""
	echo "Error: S1, S2, S3, and S4 must be equal when RandomTrailers = on." >&2
	exit 1
fi
echo "Done"

# Create directories
echo -n "Creating directories with restricted permissions... "
mkdir -p "/etc/amnezia/networks/${LAN}/peers"
echo "Done"

# Remove pre-existing AmneziaWG interface
echo -n "Removing pre-existing AmneziaWG interface... "
uci del "network.awg_${LAN}" >/dev/null 2>&1
echo "Done"

# Generate AmneziaWG server keys
echo -n "Generating AmneziaWG server keys for '${LAN}' network... "
awg genkey | tee "/etc/amnezia/networks/${LAN}/${LAN}_server_private.key" | awg pubkey > "/etc/amnezia/networks/${LAN}/${LAN}_server_public.key"
echo "Done"

# Generate or store HeaderProtectionKey (AWG 3.0 / 3.1)
if [ -z "${HEADER_PROTECTION_KEY}" ]; then
	echo -n "Generating HeaderProtectionKey for '${LAN}' network... "
	HEADER_PROTECTION_KEY="$(awg genkey)"
	echo "Done"
else
	echo -n "Using configured HeaderProtectionKey for '${LAN}' network... "
	echo "Done"
fi
printf '%s\n' "${HEADER_PROTECTION_KEY}" > "/etc/amnezia/networks/${LAN}/${LAN}_header_protection.key"

# Ensure named firewall zones exist
echo -n "Checking firewall zone names (lan/wan)... "
uci -q get firewall.lan >/dev/null || uci rename firewall.@zone[0]="lan"
uci -q get firewall.wan >/dev/null || uci rename firewall.@zone[1]="wan"
echo "Done"

# Create AmneziaWG interface
echo -n "Creating AmneziaWG 3.1 interface for '${LAN}' network... "
eval "server_port=\${AWG_${LAN}_server_port}"
eval "server_IP=\${AWG_${LAN}_server_IP}"
eval "firewall_zone=\${AWG_${LAN}_server_firewall_zone}"

uci set "network.awg_${LAN}=interface"
uci set "network.awg_${LAN}.proto=amneziawg"
uci set "network.awg_${LAN}.private_key=$(cat "/etc/amnezia/networks/${LAN}/${LAN}_server_private.key")"
uci set "network.awg_${LAN}.listen_port=${server_port}"
uci add_list "network.awg_${LAN}.addresses=${server_IP}/24"
uci set "network.awg_${LAN}.mtu=${MTU}"

# Junk, padding, and header parameters
uci_set_if_set "network.awg_${LAN}.awg_jc" "${JC}"
uci_set_if_set "network.awg_${LAN}.awg_jmin" "${JMIN}"
uci_set_if_set "network.awg_${LAN}.awg_jmax" "${JMAX}"
uci_set_if_set "network.awg_${LAN}.awg_s1" "${S1}"
uci_set_if_set "network.awg_${LAN}.awg_s2" "${S2}"
uci_set_if_set "network.awg_${LAN}.awg_s3" "${S3}"
uci_set_if_set "network.awg_${LAN}.awg_s4" "${S4}"
uci_set_if_set "network.awg_${LAN}.awg_h1" "${H1}"
uci_set_if_set "network.awg_${LAN}.awg_h2" "${H2}"
uci_set_if_set "network.awg_${LAN}.awg_h3" "${H3}"
uci_set_if_set "network.awg_${LAN}.awg_h4" "${H4}"
uci_set_if_set "network.awg_${LAN}.awg_i1" "${I1}"
uci_set_if_set "network.awg_${LAN}.awg_i2" "${I2}"
uci_set_if_set "network.awg_${LAN}.awg_i3" "${I3}"
uci_set_if_set "network.awg_${LAN}.awg_i4" "${I4}"
uci_set_if_set "network.awg_${LAN}.awg_i5" "${I5}"

# AWG 3.0 / 3.1 parameters (RandomTrailers and DisableCookies permanently enabled)
uci_set_if_set "network.awg_${LAN}.awg_header_protection_key" "${HEADER_PROTECTION_KEY}"
uci_set_if_set "network.awg_${LAN}.awg_content_padding_addition" "${CONTENT_PADDING_ADDITION}"
uci_set_if_set "network.awg_${LAN}.awg_rekey_after_time" "${REKEY_AFTER_TIME}"
uci_set_if_set "network.awg_${LAN}.awg_rekey_timeout" "${REKEY_TIMEOUT}"
uci_set_if_set "network.awg_${LAN}.awg_reject_after_time" "${REJECT_AFTER_TIME}"
uci_set_if_set "network.awg_${LAN}.awg_keepalive_timeout" "${KEEPALIVE_TIMEOUT}"
uci_set_if_set "network.awg_${LAN}.awg_max_handshake_attempts" "${MAX_HANDSHAKE_ATTEMPTS}"
uci set "network.awg_${LAN}.awg_random_trailers=1"
uci set "network.awg_${LAN}.awg_disable_cookies=1"

# Attach interface to firewall zone without overwriting existing zone members
uci -q del_list "firewall.${firewall_zone}.network=awg_${LAN}"
uci add_list "firewall.${firewall_zone}.network=awg_${LAN}"
echo "Done"

# Add firewall rule
echo -n "Adding firewall rule for '${LAN}' network... "
uci set "firewall.awg_${LAN}=rule"
uci set "firewall.awg_${LAN}.name=Allow-AmneziaWG-${LAN}"
uci set "firewall.awg_${LAN}.src=wan"
uci set "firewall.awg_${LAN}.dest_port=${server_port}"
uci set "firewall.awg_${LAN}.proto=udp"
uci set "firewall.awg_${LAN}.target=ACCEPT"
echo "Done"

# Remove existing peers
echo -n "Removing pre-existing peers... "
while uci -q delete "network.@amneziawg_awg_${LAN}[0]"; do :; done
rm -rf "/etc/amnezia/networks/${LAN}/peers/"* >/dev/null 2>&1
echo "Done"

# Generate Peers
n="0"
server_pubkey="$(cat "/etc/amnezia/networks/${LAN}/${LAN}_server_public.key")"

for username in ${user_1} ${user_2} ${user_3} ${user_4}; do
	[ "${n}" -ge "${quantity}" ] && break

	peer_name="${peer_ID}_${LAN}_${username}"
	peer_dir="/etc/amnezia/networks/${LAN}/peers/${peer_name}"

	echo ""
	# Create directory for storing peer
	echo -n "Creating directory for peer '${peer_name}'... "
	mkdir -p "${peer_dir}"
	echo "Done"

	# Generate peer keys
	echo -n "Generating peer keys for '${peer_name}'... "
	awg genkey | tee "${peer_dir}/${peer_name}_private.key" | awg pubkey > "${peer_dir}/${peer_name}_public.key"
	echo "Done"

	# Generate Pre-shared key
	echo -n "Generating peer PSK for '${peer_name}'... "
	awg genpsk > "${peer_dir}/${peer_name}.psk"
	echo "Done"

	peer_privkey="$(cat "${peer_dir}/${peer_name}_private.key")"
	peer_pubkey="$(cat "${peer_dir}/${peer_name}_public.key")"
	peer_psk="$(cat "${peer_dir}/${peer_name}.psk")"

	# Add peer to server UCI config
	echo -n "Adding '${peer_name}' to AmneziaWG server... "
	uci add network "amneziawg_awg_${LAN}" >/dev/null 2>&1
	uci set "network.@amneziawg_awg_${LAN}[-1].public_key=${peer_pubkey}"
	uci set "network.@amneziawg_awg_${LAN}[-1].preshared_key=${peer_psk}"
	uci set "network.@amneziawg_awg_${LAN}[-1].description=${peer_name}"
	uci add_list "network.@amneziawg_awg_${LAN}[-1].allowed_ips=${interface}.${peer_IP}/32"
	uci set "network.@amneziawg_awg_${LAN}[-1].route_allowed_ips=1"
	uci set "network.@amneziawg_awg_${LAN}[-1].persistent_keepalive=25"
	echo "Done"

	# Create peer configuration (AmneziaWG 3.1 format)
	echo -n "Creating AWG 3.1 config for '${peer_name}'... "
	{
		cat <<EOF
[Interface]
Address = ${interface}.${peer_IP}/32
PrivateKey = ${peer_privkey}
DNS = ${server_IP}
MTU = ${MTU}
Jc = ${JC}
Jmin = ${JMIN}
Jmax = ${JMAX}
S1 = ${S1}
S2 = ${S2}
S3 = ${S3}
S4 = ${S4}
H1 = ${H1}
H2 = ${H2}
H3 = ${H3}
H4 = ${H4}
EOF
		conf_line_if_set "I1" "${I1}"
		conf_line_if_set "I2" "${I2}"
		conf_line_if_set "I3" "${I3}"
		conf_line_if_set "I4" "${I4}"
		conf_line_if_set "I5" "${I5}"
		conf_line_if_set "HeaderProtectionKey" "${HEADER_PROTECTION_KEY}"
		conf_line_if_set "ContentPaddingAddition" "${CONTENT_PADDING_ADDITION}"
		conf_line_if_set "RekeyAfterTime" "${REKEY_AFTER_TIME}"
		conf_line_if_set "RekeyTimeout" "${REKEY_TIMEOUT}"
		conf_line_if_set "RejectAfterTime" "${REJECT_AFTER_TIME}"
		conf_line_if_set "KeepaliveTimeout" "${KEEPALIVE_TIMEOUT}"
		conf_line_if_set "MaxHandshakeAttempts" "${MAX_HANDSHAKE_ATTEMPTS}"
		cat <<EOF
RandomTrailers = on
DisableCookies = on

[Peer]
PublicKey = ${server_pubkey}
PresharedKey = ${peer_psk}
PersistentKeepalive = 25
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = ${DDNS}:${server_port}
EOF
	} > "${peer_dir}/${peer_name}.conf"
	echo "Done"

	# Increment counters
	peer_ID=$((peer_ID + 1))
	peer_IP=$((peer_IP + 1))
	n=$((n + 1))
done

# Commit UCI changes
echo ""
echo -n "Committing UCI changes... "
uci commit network
uci commit firewall
echo "Done"

# Restart AmneziaWG interface
echo -n "Restarting AmneziaWG interface... "
ifup "awg_${LAN}"
echo "Done"

# Restart firewall
echo -n "Restarting firewall... "
service firewall restart >/dev/null 2>&1
echo "Done"
